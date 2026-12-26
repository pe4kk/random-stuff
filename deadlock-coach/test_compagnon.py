"""python -m unittest : le compagnon, sans réseau ni Steam."""
import json
import os
import tempfile
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest import mock

import coach
import compagnon as c

NOMS = {1: "Haze", 10: "Paradox"}


def joueur(place, equipe, metres, morts=(), **k):
    """Joueur immobile, à `metres` de l'origine."""
    return {"account_id": 100 + place, "player_slot": place, "team": equipe, "hero_id": 10 if place == 1 else 1,
            "kills": 1, "deaths": len(morts), "assists": 2, "death_details": list(morts), "metres": metres,
            "stats": [{"time_stamp_s": 540, "net_worth": 1000 * place}], **k}


def mort(t, tueur=7, duree=20):
    return {"game_time_s": t, "death_duration_s": duree, "killer_player_slot": tueur,
            "death_pos": {"x": 0, "y": 0, "z": 0}}


def partie(joueurs, identifiant=5, debut=1000, trajets=True):
    n = 1300
    chemins = [{"player_slot": j["player_slot"], "x_min": 0, "x_max": 20000, "y_min": 0, "y_max": 20000,
                "x_pos": [round(j["metres"] * c.UNITES_PAR_METRE)] * n, "y_pos": [0] * n} for j in joueurs]
    return {"match_info": {"match_id": identifiant, "start_time": debut, "duration_s": 1250, "winning_team": 0,
                           "players": joueurs, "match_paths": {"interval_s": 1.0, "x_resolution": 20000,
                           "y_resolution": 20000, "paths": chemins} if trajets else None}}


def bilan(date, isolee, enchainee=0):
    return {"date": date, "positions": True,
            "compte_erreurs": {"isolee": isolee, "inferiorite": 0, "enchainee": enchainee}}


class Analyse(unittest.TestCase):
    def erreurs(self, morts, *autres):
        return [m["erreurs"] for m in c.analyser(partie([joueur(1, 0, 0, morts), *autres]), 101, NOMS)["morts"]]

    def test_isole_ou_accompagne(self):
        ennemi = joueur(7, 1, 10)
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 200), ennemi), [["isolee"]])
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 20), ennemi), [[]])
        self.assertEqual(self.erreurs([mort(300)], joueur(2, 0, 200), ennemi), [[]])  # phase de lane

    def test_allie_mort_ne_compte_pas(self):
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 20, [mort(890)]), joueur(7, 1, 10)), [["isolee"]])

    def test_inferiorite_et_tueur_lointain(self):
        loin = joueur(7, 1, 60)
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 20), loin, joueur(8, 1, 5), joueur(9, 1, 5)),
                         [["inferiorite"]])
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 20), joueur(6, 1, 60), joueur(8, 1, 5),
                                      joueur(9, 1, 5)), [[]])

    def test_morts_enchainees(self):
        pres = joueur(2, 0, 20)
        self.assertEqual(self.erreurs([mort(600), mort(700), mort(900)], pres), [[], ["enchainee"], []])

    def test_sans_trajets(self):
        b = c.analyser(partie([joueur(1, 0, 0, [mort(900)]), joueur(7, 1, 5)], trajets=False), 101, NOMS)
        self.assertEqual((b["positions"], b["morts"][0]["erreurs"], b["morts"][0]["allies"]), (False, [], None))

    def test_bilan(self):
        b = c.analyser(partie([joueur(1, 0, 0, [mort(900, tueur=None)]), joueur(3, 0, 0), joueur(7, 1, 5)]), 101, NOMS)
        self.assertEqual((b["heros"], b["victoire"], b["kda"], b["duree"]), ("Paradox", True, [1, 1, 2], "20:50"))
        self.assertEqual(b["souls"][0], {"minute": 9, "moi": 1000, "moyenne": 5000})
        self.assertEqual(b["morts"][0]["tueur"], "sbires ou structure")
        with self.assertRaises(coach.Erreur):
            c.analyser(partie([joueur(1, 0, 0)]), 999, NOMS)


class Objectif(unittest.TestCase):
    def test_choix_puis_stable_puis_recalcule(self):
        bilans = [bilan(1, 4, 1), bilan(2, 3, 1)]
        o = c.calculer_objectif(bilans, None)
        self.assertEqual((o["erreur"], o["maximum"], o["moyenne"]), ("isolee", 3, 3.5))
        bilans += [bilan(d, 1, 3) for d in range(3, 7)]
        self.assertEqual(c.calculer_objectif(bilans, o), o)
        self.assertEqual([p["reussi"] for p in c.progression(bilans, o)], [True] * 4)
        bilans.append(bilan(7, 1, 3))
        self.assertEqual(c.calculer_objectif(bilans, o)["erreur"], "enchainee")

    def test_rien_a_corriger(self):
        self.assertIsNone(c.calculer_objectif([bilan(1, 0)], None))


class Boucle(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dossier = Path(tmp.name)
        base = coach.ouvrir_base(":memory:")
        self.addCleanup(base.close)
        self.comp = c.Compagnon({"ia": {"modeles": ["m"]}}, {}, 101, base, self.dossier)
        self.appels = []
        muet = mock.patch("builtins.print")
        muet.start()
        self.addCleanup(muet.stop)

    def faux(self, disponible=True):
        def api(chemin, corps=None):
            self.appels.append((chemin, corps))
            if "heroes" in chemin:
                return [{"id": i, "name": n} for i, n in NOMS.items()]
            if "metadata" in chemin:
                if not disponible:
                    raise urllib.error.HTTPError("u", 404, "r", {}, None)
                return partie([joueur(1, 0, 0, [mort(900)]), joueur(7, 1, 5)])
            if "match-history" in chemin:
                return [{"match_id": 5, "start_time": 1000}]
        return mock.patch.object(c, "api", api)

    def test_cache_steam(self):
        f = self.dossier / "ab" / "x"
        f.parent.mkdir()
        f.write_bytes(b"\0\1http://replay404.valve.net/1422450/158978192_123456.meta.bz2\0")
        attendu = {158978192: {"match_id": 158978192, "cluster_id": 404, "metadata_salt": 123456}}
        self.assertEqual(c.parties_du_cache(self.dossier, 0), attendu)
        os.utime(f, (1, 1))
        self.assertEqual(c.parties_du_cache(self.dossier, time.time() - 60), {})
        self.assertEqual(c.parties_du_cache(None, 0), {})

    def test_partie_analysee_une_fois(self):
        with self.faux():
            self.comp.tour(None, 0, True)
            self.comp.tour(None, 0, True)
        self.assertEqual(sum("metadata" in a for a, _ in self.appels), 1)
        self.assertEqual(self.comp.etat["objectif"]["erreur"], "isolee")
        self.assertEqual(len(self.comp.etat["parties"]), 1)

    def test_premier_lancement(self):
        """L'objectif part de toutes les parties déjà jouées, et le suivi commence à zéro."""
        for i, morts in enumerate(([mort(900)], [mort(700), mort(900), mort(1100)]), 1):
            b = c.analyser(partie([joueur(1, 0, 0, morts), joueur(7, 1, 5)], i, i), 101, NOMS)
            self.comp.base.execute("INSERT INTO parties VALUES(?,?,?)", (i, i, json.dumps(b)))
        self.comp.publier()
        self.assertEqual(self.comp.etat["objectif"]["moyenne"], 2)
        self.assertEqual(self.comp.etat["progression"], [])

    def test_donnees_absentes(self):
        sels = {"match_id": 5, "cluster_id": 1, "metadata_salt": 2}
        with self.faux(disponible=False):
            self.comp.essayer(5, sels)
            self.comp.essayer(5, sels)  # trop tôt : pas de nouvel appel
        self.assertEqual(sum("metadata" in a for a, _ in self.appels), 1)
        self.assertIn(("/matches/salts", [sels]), self.appels)

    def test_regle_liee_par_l_ia(self):
        regle = {"titre": "Groupe-toi", "quoi_faire": "q", "erreur": "e", "sources": []}
        (self.dossier / "paradox.json").write_text(json.dumps([regle]), encoding="utf-8")
        self.comp.cles = {"gemini": "k"}
        with self.faux(), mock.patch.object(coach.Gemini, "json", lambda *a: {"resume": "r", "regle": 1}):
            self.comp.essayer(5)
        self.assertEqual(self.comp.bilans()[0]["regle"], regle)

    def test_page(self):
        self.comp.publier()
        serveur = c.servir(self.comp, 0)
        self.addCleanup(serveur.server_close)
        self.addCleanup(serveur.shutdown)
        racine = f"http://127.0.0.1:{serveur.server_port}"
        self.assertIn(b"Compagnon Deadlock", urllib.request.urlopen(racine).read())
        self.assertEqual(json.load(urllib.request.urlopen(racine + "/etat.json"))["parties"], [])
        with self.assertRaises(urllib.error.HTTPError):
            urllib.request.urlopen(racine + "/cles.toml")


if __name__ == "__main__":
    unittest.main()
