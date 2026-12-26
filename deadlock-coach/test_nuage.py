"""python -m unittest : passage dans le cloud, sans réseau, avec de fausses réponses Google."""
import io
import json
import tempfile
import time
import tomllib
import unittest
import urllib.error
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

import coach
import compagnon
import nuage
import test_coach
from test_coach import erreur, fiche


class Google(test_coach.Google):
    def __call__(self, url, cle=None, corps=None, delai=60):
        if "/oembed?" in url:
            return b'{"title": "Deadlock guide", "author_name": "Ch"}'
        return super().__call__(url, cle, corps, delai)


class Nuage(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.notes = Path(tmp.name) / "notes"
        self.config = tomllib.loads((coach.ICI / "config.toml").read_text(encoding="utf-8"))
        self.config.update(videos=["aaaaaaaaaaa"], chaines=[])
        self.config["limites"].update(minutes_par_morceau=10, duree_max=20, minutes_par_jour=340)
        pause = mock.patch.object(coach.time, "sleep")
        pause.start()
        self.addCleanup(pause.stop)

    def passage(self, http, minutes=9):
        sortie = io.StringIO()
        with mock.patch.object(coach, "http", http), redirect_stdout(sortie):
            nuage.passage(self.notes, self.config, minutes)
        return sortie.getvalue()

    def lire(self, nom):
        return json.loads((self.notes / nom).read_text(encoding="utf-8"))

    def contenu(self):
        return {f.relative_to(self.notes).as_posix(): f.read_bytes() for f in self.notes.rglob("*") if f.is_file()}

    def test_regarde_puis_se_souvient(self):
        g = Google([], [fiche(conseil="Prends l'épée")])
        texte = self.passage(g)
        self.assertIn("Vidéos terminées : 1 (encore 0 à voir)", texte)
        self.assertIn("plus de vidéo", texte)
        d = self.lire("videos/aaaaaaaaaaa.json")
        self.assertEqual((d["video"]["statut"], d["fiches"][0]["conseil"]), ("vue", "Prends l'épée"))
        self.assertIsInstance(d["video"]["resumes"], list)
        self.assertIn("épée", (self.notes / "videos/aaaaaaaaaaa.json").read_text(encoding="utf-8"))
        self.assertGreater(self.lire("etat.json")["consommation"][0]["secondes"], 0)
        # Aucune règle demandée à Gemini : c'est Claude qui les écrit.
        self.assertFalse([c for _, c in g.appels if c and "regles" in
                          c["generationConfig"]["responseJsonSchema"]["properties"]])
        avant, g.appels = self.contenu(), []
        self.assertIn("Nouvelles notes : 0", self.passage(g))
        self.assertEqual(self.contenu(), avant)  # aucune différence git
        self.assertFalse([u for u, _ in g.appels if "generateContent" in u])

    def test_quota_au_milieu_puis_reprise(self):
        """Le premier morceau est déjà dans les fichiers quand le quota coupe le second."""
        g = Google([], [fiche()])
        morceaux = []

        def http(url, cle=None, corps=None, delai=60):
            if corps:
                if morceaux:
                    raise erreur(429)
                morceaux.append(corps)
            return g(url, cle, corps, delai)
        texte = self.passage(http)
        self.assertIn("Arrêt : quota Gemini atteint", texte)
        self.assertIn("Vidéos terminées : 0 (encore 1 à voir)", texte)
        d = self.lire("videos/aaaaaaaaaaa.json")
        self.assertEqual((d["video"]["statut"], d["video"]["vu_jusqua"], len(d["fiches"])), ("a_voir", 600, 1))
        g.appels.clear()
        self.passage(g)
        debuts = [c["contents"][0]["parts"][0]["videoMetadata"]["startOffset"] for _, c in g.appels if c]
        self.assertEqual(debuts[0], "600s")
        self.assertEqual(self.lire("videos/aaaaaaaaaaa.json")["video"]["statut"], "vue")

    def test_arret_force_garde_les_morceaux(self):
        g = Google([], [fiche()])

        def http(url, cle=None, corps=None, delai=60):
            if corps and self.contenu():
                raise SystemExit(143)
            return g(url, cle, corps, delai)
        with self.assertRaises(SystemExit):
            self.passage(http)
        self.assertEqual(len(self.lire("videos/aaaaaaaaaaa.json")["fiches"]), 1)

    def test_duree_maximale(self):
        g = Google([], [fiche()])
        self.assertIn("durée maximale atteinte", self.passage(g, minutes=-1))
        self.assertFalse([u for u, _ in g.appels if "generateContent" in u])
        self.assertEqual(self.lire("etat.json")["videos"][0]["id"], "aaaaaaaaaaa")

    def test_cle_absente_n_est_pas_une_erreur(self):
        for e in (erreur(403), urllib.error.URLError(OSError("Tunnel connection failed: 403 Forbidden"))):
            self.assertIn("clé Gemini absente", self.passage(mock.Mock(side_effect=e)))

    def test_panne_ou_fichier_abime(self):
        with mock.patch.object(nuage, "NOTES", self.notes), mock.patch("sys.stderr", io.StringIO()), \
                mock.patch.object(coach, "http", side_effect=urllib.error.URLError("coupé")):
            self.assertEqual(nuage.principal([]), 1)
            (self.notes / "etat.json").write_text("{abîmé", encoding="utf-8")
            avant = self.contenu()
            self.assertEqual(nuage.principal([]), 1)
        self.assertEqual(self.contenu(), avant)

    def test_colonnes_generiques(self):
        """Colonne ajoutée, retirée ou absente : rien n'est perdu et rien ne casse."""
        base = coach.ouvrir_base(":memory:")
        base.execute("ALTER TABLE fiches ADD COLUMN nouvelle TEXT")
        base.execute("INSERT INTO videos(id,titre,statut) VALUES('aaaaaaaaaaa','[Deadlock] é','a_voir')")
        base.execute("INSERT INTO fiches(video,seconde,nouvelle) VALUES('aaaaaaaaaaa',5,'[1, 2]')")
        nuage.sauver(base, self.notes)
        base.close()
        fichier = self.notes / "videos" / "aaaaaaaaaaa.json"
        self.assertEqual(self.lire("videos/aaaaaaaaaaa.json")["fiches"][0]["nouvelle"], [1, 2])
        ancien = {"video": {"id": "bbbbbbbbbbb", "inconnue": 1}, "fiches": [{"seconde": 3}]}
        fichier.with_name("bbbbbbbbbbb.json").write_text(json.dumps(ancien), encoding="utf-8")
        base = nuage.reconstruire(self.notes)
        self.addCleanup(base.close)
        self.assertEqual([tuple(l) for l in base.execute("SELECT id, titre, statut FROM videos ORDER BY id")],
                         [("aaaaaaaaaaa", "[Deadlock] é", "a_voir"), ("bbbbbbbbbbb", None, "a_voir")])

    def test_fichier_de_video_plus_recent_que_l_etat(self):
        """Arrêt entre les deux écritures : la vidéo n'est pas regardée deux fois."""
        self.passage(Google([], [fiche()]))
        etat = self.lire("etat.json")
        etat["videos"][0]["statut"] = "a_voir"
        (self.notes / "etat.json").write_text(json.dumps(etat), encoding="utf-8")
        base = nuage.reconstruire(self.notes)
        self.addCleanup(base.close)
        self.assertEqual(base.execute("SELECT statut FROM videos").fetchone()[0], "vue")

    def test_minutes_du_jour(self):
        self.config["limites"]["minutes_par_jour"] = 5
        with mock.patch.object(time, "time", return_value=1000.0):
            self.assertIn("minutes du jour utilisées", self.passage(Google([], [fiche()])))


class ReglesPubliees(unittest.TestCase):
    def test_lisibles_par_le_pc(self):
        for f in (nuage.NOTES / "regles").glob("*.json"):
            compagnon.regles_valides(f.read_bytes())


if __name__ == "__main__":
    unittest.main()
