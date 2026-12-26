"""python -m unittest : tests sans réseau, avec de fausses réponses Google."""
import io
import json
import sqlite3
import tempfile
import tomllib
import unittest
import urllib.error
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

import coach

HIER = (datetime.now(timezone.utc) - timedelta(days=1)).strftime("%Y-%m-%d")
VIEUX = (datetime.now(timezone.utc) - timedelta(days=200)).strftime("%Y-%m-%d")


def fiche(**k):
    return {"heros": "Paradox", "type": "principe", "situation": "s", "conseil": "c", "erreur": "e",
            "passage": "p", "minute": "2:05", "a_revoir": False, "theme": "lane", "importance": 3, "details": "d", "pourquoi": "", **k}


def gemini_dit(objet):
    return json.dumps({"candidates": [{"finishReason": "STOP",
                       "content": {"parts": [{"text": json.dumps(objet)}]}}]}).encode()


def erreur(code, message="x"):
    return urllib.error.HTTPError("u", code, "r", {},
                                  io.BytesIO(json.dumps({"error": {"message": message}}).encode()))


def details(i, titre="Deadlock Paradox guide", duree="PT10M", date=HIER, vues="5000"):
    return {"id": i, "snippet": {"title": titre, "channelTitle": "Ch" + i[0], "publishedAt": date + "T00:00:00Z",
            "liveBroadcastContent": "none"}, "contentDetails": {"duration": duree},
            "statistics": {"viewCount": vues}}


class Google:
    """Faux serveur : renvoie vidéos, fiches, zooms et règles."""
    def __init__(self, videos, fiches, verdict="confirme", echec=None):
        self.videos, self.fiches, self.verdict, self.echec, self.appels = videos, fiches, verdict, echec, []

    def __call__(self, url, cle=None, corps=None, delai=60):
        self.appels.append((url, corps))
        if "/models?" in url:
            return json.dumps({"models": []}).encode()
        if "/search?" in url:
            return json.dumps({"items": [{"id": {"videoId": v["id"]}} for v in self.videos]}).encode()
        if "/videos?" in url:
            return json.dumps({"items": [v for v in self.videos if v["id"] in url]}).encode()
        if self.echec:
            raise self.echec()
        champs = corps["generationConfig"]["responseJsonSchema"]["properties"]
        if "verdict" in champs:
            return gemini_dit({"verdict": self.verdict, "description": "on voit"})
        if "regles" in champs:
            return gemini_dit({"regles": [
                {"titre": "Vraie", "quoi_faire": "q", "erreur": "e", "verification": "v", "fiches": [1, 999]},
                {"titre": "Inventée", "quoi_faire": "q", "erreur": "e", "verification": "v", "fiches": [999]}],
                "contradictions": []})
        return gemini_dit({"est_deadlock": True, "resume": "r", "fiches": self.fiches})


class Tests(unittest.TestCase):
    def setUp(self):
        self.config = tomllib.loads((coach.ICI / "config.toml").read_text(encoding="utf-8"))
        self.config.update(videos=[], chaines=[])  # indépendant des choix du joueur
        self.base = coach.ouvrir_base(":memory:")
        self.addCleanup(self.base.close)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dossier = Path(tmp.name)
        self.gemini = coach.Gemini("k", ["m1", "m2"], attente=0)

    def nourrir(self, google):
        with mock.patch.object(coach, "http", google), mock.patch("builtins.print"):
            coach.nourrir(self.base, self.gemini, self.config, {"youtube": "y"}, self.dossier)

    def statuts(self):
        return {l["id"]: l["statut"] for l in self.base.execute("SELECT * FROM videos")}

    def test_formats(self):
        for lien in ("https://www.youtube.com/watch?v=abcdefghijk&t=3s", "https://youtu.be/abcdefghijk?si=1",
                     "abcdefghijk", "https://www.youtube.com/watch?list=PL1&v=abcdefghijk"):
            self.assertEqual(coach.id_video(lien), "abcdefghijk")
        self.assertIsNone(coach.id_video("https://www.youtube.com/@quelquun"))
        self.assertEqual(coach.duree_iso("PT1H2M3S"), 3723)
        self.assertIsNone(coach.duree_iso(None))
        self.assertEqual(coach.secondes("1:02:03"), 3723)
        self.assertIsNone(coach.secondes("vers 3 min"))

    def test_flux(self):
        xml = ('<feed xmlns:yt="http://www.youtube.com/xml/schemas/2015" xmlns:media="http://search.yahoo.com/mrss/"'
               ' xmlns="http://www.w3.org/2005/Atom"><entry><yt:videoId>abcdefghijk</yt:videoId><title>T</title>'
               '<author><name>C</name></author><published>2026-01-02T00:00:00+00:00</published><media:group>'
               '<media:description>Deadlock</media:description><media:community><media:statistics views="42"/>'
               '</media:community></media:group></entry></feed>')
        v, = coach.lire_flux(xml)
        self.assertEqual((v["id"], v["chaine"], v["publiee"], v["texte"], v["vues"]),
                         ("abcdefghijk", "C", "2026-01-02", "Deadlock", 42))
        court = xml.replace("<title>", '<link rel="alternate" href="https://www.youtube.com/shorts/abcdefghijk"/><title>')
        self.assertFalse(coach.convient(next(coach.lire_flux(court)), {**self.config["limites"],
                                        "vues_min": 0, "age_max_jours": 99999}))
        self.assertTrue(coach.convient(v, {**self.config["limites"], "vues_min": 0, "age_max_jours": 99999}))

    def test_fiches_douteuses_rejetees(self):
        r = {"est_deadlock": True, "fiches": [fiche(), fiche(minute="59:00"), fiche(heros="Haze"),
                                              fiche(passage=" "), fiche(minute="?"), "n'importe quoi"]}
        self.assertEqual(len(coach.fiches_valides(r, ["Paradox"], 0, 600)), 1)
        self.assertEqual(coach.fiches_valides({**r, "est_deadlock": False}, ["Paradox"], 0, 600), [])

    def test_parcours_complet(self):
        g = Google([details("aaaaaaaaaaa"), details("bbbbbbbbbbb", titre="Database deadlock", duree="PT50S"),
                    details("ccccccccccc", titre="Autre jeu")], [fiche(a_revoir=True)])
        self.nourrir(g)
        self.assertEqual(self.statuts(), {"aaaaaaaaaaa": "vue"})
        self.assertEqual(self.base.execute("SELECT vu FROM fiches").fetchone()[0], "on voit")
        texte = (self.dossier / "paradox.md").read_text(encoding="utf-8")
        self.assertIn("watch?v=aaaaaaaaaaa&t=125s", texte)
        self.assertNotIn("Inventée", texte)
        zoom = [c for _, c in g.appels if c and c["contents"][0]["parts"][0].get("videoMetadata", {}).get("fps")][0]
        self.assertEqual(zoom["contents"][0]["parts"][0]["videoMetadata"]["startOffset"], "121s")
        avant = len([1 for u, _ in g.appels if "generateContent" in u])
        self.nourrir(g)  # deuxième passage : rien n'est revu
        self.assertEqual(len([1 for u, _ in g.appels if "generateContent" in u]), avant)

    def test_minute_comptee_depuis_le_morceau(self):
        """Gemini compte parfois depuis le début du morceau, parfois depuis celui de la vidéo."""
        r = {"est_deadlock": True, "fiches": [fiche(minute="2:05"), fiche(minute="12:05"), fiche(minute="25:00")]}
        self.assertEqual([f["seconde"] for f in coach.fiches_valides(r, ["Paradox"], 600, 1200)], [725, 725])

    def test_longue_video_par_morceaux_et_reprise(self):
        self.config["limites"].update(minutes_par_jour=21, minutes_par_morceau=10)
        g = Google([details("aaaaaaaaaaa", duree="PT31M")], [fiche(minute="1:00")])
        sauvegardes = []
        coach_http = mock.patch.object(coach, "http", g)
        with coach_http, mock.patch("builtins.print"):
            for _ in range(2):  # le deuxième passage du même jour ne dépasse pas le budget
                coach.nourrir(self.base, self.gemini, self.config, {"youtube": "y"}, self.dossier,
                              regles=False, apres=lambda: sauvegardes.append(1))
            self.assertEqual((len(sauvegardes), self.statuts()), (2, {"aaaaaaaaaaa": "a_voir"}))
            self.base.execute("DELETE FROM consommation")  # le lendemain
            coach.nourrir(self.base, self.gemini, self.config, {"youtube": "y"}, self.dossier, regles=False)
        extraits = [c["contents"][0]["parts"][0]["videoMetadata"] for _, c in g.appels if c]
        self.assertEqual([(e["startOffset"], e["endOffset"]) for e in extraits],
                         [("0s", "600s"), ("600s", "1200s"), ("1200s", "1860s")])  # pas de miette d'une minute
        self.assertEqual([l[0] for l in self.base.execute("SELECT seconde FROM fiches")], [60, 660, 1260])
        self.assertEqual(self.statuts(), {"aaaaaaaaaaa": "vue"})
        self.assertFalse(list(self.dossier.glob("*")))  # aucune règle demandée

    def test_fin_d_une_video_de_duree_inconnue(self):
        """Sans clé YouTube, seule l'erreur de Google indique que la vidéo est finie."""
        self.base.execute("INSERT INTO videos(id, titre, publiee) VALUES('aaaaaaaaaaa', 't', ?)", (HIER,))
        reponses = [{"est_deadlock": True, "resume": "r", "fiches": [fiche()]}, coach.HorsVideo("fini")]
        with mock.patch.object(self.gemini, "json", side_effect=reponses), mock.patch("builtins.print"), \
                mock.patch.object(self.gemini, "disponibles"), mock.patch.object(coach, "decouvrir"):
            coach.nourrir(self.base, self.gemini, self.config, {}, self.dossier, regles=False)
        self.assertEqual(self.statuts(), {"aaaaaaaaaaa": "vue"})

    def test_modele_bloque(self):
        """Un modèle qui ne répond pas est quitté tout de suite, sans être réessayé."""
        appels = []

        def http(url, *a, **k):
            appels.append(url)
            if "m1" in url:
                raise TimeoutError
            return gemini_dit({"ok": 1})
        with mock.patch.object(coach, "http", http):
            self.gemini.json([], {})
        self.assertEqual((len(appels), self.gemini.modeles, self.gemini.utilise), (2, ["m2"], "m2"))

    def test_temps_limite(self):
        g = Google([details("aaaaaaaaaaa")], [fiche()])
        with mock.patch.object(coach, "http", g), mock.patch("builtins.print"):
            coach.nourrir(self.base, self.gemini, self.config, {"youtube": "y"}, self.dossier, jusqua=1)
        self.assertEqual(self.statuts(), {"aaaaaaaaaaa": "a_voir"})

    def test_ancienne_base(self):
        chemin = self.dossier / "vieux.db"
        base = sqlite3.connect(chemin)
        base.execute("CREATE TABLE fiches(id INTEGER PRIMARY KEY, video TEXT)")
        base.execute("INSERT INTO fiches(video) VALUES('v')")
        base.commit()
        base.close()
        base = coach.ouvrir_base(chemin)
        self.addCleanup(base.close)
        self.assertEqual(tuple(base.execute("SELECT video, details FROM fiches").fetchone()), ("v", None))

    def test_zoom_contredit(self):
        self.nourrir(Google([details("aaaaaaaaaaa")], [fiche(a_revoir=True)], verdict="contredit"))
        self.assertEqual(self.base.execute("SELECT count(*) FROM fiches").fetchone()[0], 0)

    def test_budget_du_jour(self):
        self.config["limites"]["minutes_par_jour"] = 25
        self.nourrir(Google([details(c * 11) for c in "abcd"], [fiche()]))
        self.assertEqual(sorted(self.statuts().values()), ["a_voir", "a_voir", "vue", "vue"])

    def test_quota_epuise_ne_fait_pas_abandonner(self):
        g = Google([details("aaaaaaaaaaa"), details("bbbbbbbbbbb")], [], echec=lambda: erreur(429))
        for _ in range(4):
            self.gemini.modeles = ["m1", "m2"]
            self.nourrir(g)
        self.assertEqual(set(self.statuts().values()), {"a_voir"})
        # La vidéo qui bloque passe derrière l'autre à chaque fois.
        self.assertEqual([l[0] for l in self.base.execute("SELECT essais FROM videos")], [2, 2])

    def test_cle_refusee_arrete_tout(self):
        def http(url, *a, **k):
            raise erreur(400, "API key not valid")
        with self.assertRaises(coach.Erreur):
            self.nourrir(http)
        self.assertEqual(self.statuts(), {})

    def test_panne_de_google_n_accuse_pas_la_cle(self):
        def http(url, *a, **k):
            raise erreur(503)
        with mock.patch.object(coach, "http", http), self.assertRaises(coach.Indisponible):
            self.gemini.disponibles()

    def test_video_illisible_abandonnee(self):
        g = Google([details("aaaaaaaaaaa")], [], echec=lambda: erreur(400))
        for _ in range(3):
            self.nourrir(g)
        self.assertEqual(self.statuts(), {"aaaaaaaaaaa": "abandonnee"})

    def test_modele_de_secours(self):
        def http(url, *a, **k):
            if "/m1:" in url:
                raise erreur(404)
            return gemini_dit({"ok": 1})
        with mock.patch.object(coach, "http", http):
            self.assertEqual(self.gemini.json([], {}), {"ok": 1})

    def test_build_perime(self):
        self.base.execute("INSERT INTO videos(id,publiee) VALUES('v',?)", (VIEUX,))
        for t in ("build", "principe"):
            self.base.execute("INSERT INTO fiches(video,heros,type) VALUES('v','Paradox',?)", (t,))
        self.assertEqual([f["type"] for f in coach.fiches_utiles(self.base, "Paradox", self.config["limites"])],
                         ["principe"])

    def test_imposee_sans_cle(self):
        """Le titre arrive sans clé, même pour une vidéo déjà enregistrée sans titre."""
        self.config["videos"] = ["https://youtu.be/abcdefghijk"]
        with mock.patch.object(coach, "http", side_effect=OSError):
            coach.decouvrir(self.base, self.config, {})
        self.assertEqual(self.statuts(), {"abcdefghijk": "a_voir"})
        with mock.patch.object(coach, "http", return_value=b'{"title": "T", "author_name": "C"}'):
            coach.decouvrir(self.base, self.config, {})
        self.assertEqual(self.base.execute("SELECT titre, chaine FROM videos").fetchone()[:], ("T", "C"))

    def test_quota_du_jour_sans_insister(self):
        corps = json.dumps({"error": {"message": "x", "details": [
            {"violations": [{"quotaId": "GenerateRequestsPerDayPerProjectPerModel-FreeTier"}]},
            {"retryDelay": "31.5s"}]}}).encode()
        self.assertEqual(coach.lire_429(corps), (True, 31.5))
        appels = []

        def http(url, *a, **k):
            appels.append(url)
            raise urllib.error.HTTPError("u", 429, "r", {}, io.BytesIO(corps))
        with mock.patch.object(coach, "http", http), self.assertRaises(coach.Indisponible):
            self.gemini.json([], {})
        self.assertEqual(len(appels), 2)  # une fois par modèle

    def test_reponse_de_mauvaise_forme(self):
        for r in ([], {"autre": 1}):
            with mock.patch.object(coach, "http", return_value=gemini_dit(r)), \
                    self.assertRaises(coach.VideoIllisible):
                self.gemini.json([], {"required": ["ok"]})


if __name__ == "__main__":
    unittest.main()
