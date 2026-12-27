import json
import tempfile
import unittest
from pathlib import Path

import compagnon
import moteur

ICI = Path(__file__).resolve().parent
TERRAIN = {"lanes": {"jaune": [[.2, .2], [.2, .8]], "bleue": [[.5, 0], [.5, 1]], "verte": [[.8, .2], [.8, .8]]}}


def regle(titre, pour=(), quand=None):
    return {"titre": titre, "pour": list(pour), **({"quand": quand} if quand else {})}


def onglet(*regles, nom="macro", heros=False, titre="Macro"):
    return {"nom": nom, "titre": titre, "heros": heros, "regles": list(regles)}


class Points(unittest.TestCase):
    def titres(self, **faits):
        return [p["titre"] for p in moteur.points({"seconde": 900, "duree": 120, **faits})]

    def test_erreurs(self):
        self.assertEqual(self.titres(allies=0, ennemis=3, chez_eux=True), ["Seul contre 3 chez eux"])
        self.assertEqual(self.titres(allies=1, ennemis=4), ["Vous étiez 2 contre 4"])
        self.assertEqual(self.titres(allies=0, ennemis=3, chez_eux=True, seconde=200), [])  # en lane, c'est normal
        self.assertEqual(self.titres(revenu=True, duree=40), ["Mort 40 s après ton retour"])
        self.assertEqual(self.titres(vie=30.4), ["Déjà à 30 % de vie"])
        self.assertEqual(self.titres(), [])

    def test_trois_au_plus(self):
        self.assertEqual(len(self.titres(allies=0, ennemis=3, chez_eux=True, revenu=True, duree=40, vie=20,
                                         souls=5000, valeur=20000, ultime=True)), 3)


class Situer(unittest.TestCase):
    def test_lieux(self):
        def ou(x, y, sud=True):
            return moteur.situer([x, y], sud, TERRAIN)
        self.assertEqual(ou(.2, .3), ("lane", "sur la lane jaune, côté ennemi"))
        self.assertEqual(ou(.2, .3, False), ("lane", "sur la lane jaune, de ton côté"))
        self.assertEqual(ou(.8, .5), ("lane", "sur la lane verte"))
        self.assertEqual(ou(.35, .7), ("jungle", "dans la jungle, de ton côté"))
        self.assertEqual(ou(.5, .5)[0], "centre")
        self.assertEqual((ou(.5, .95)[0], ou(.5, .95, False)[0]), ("base", "base ennemie"))
        self.assertEqual(moteur.situer(None, True, TERRAIN), (None, None))
        self.assertEqual(moteur.situer([.35, .7], True, None)[0], "jungle")  # carte pas encore téléchargée


class Choisir(unittest.TestCase):
    def choix(self, regles, deja=(), **faits):
        faits = {"seconde": 900, **faits}
        c = moteur.choisir([onglet(*regles)], faits, moteur.points(faits), deja)
        return c and c["titre"]

    def test_situation(self):
        ivy = regle("Contre Ivy", quand=[{"tueur": ["Ivy"], "minute": [8, None]}])
        self.assertEqual(self.choix([ivy], tueur="Ivy"), "Contre Ivy")
        self.assertIsNone(self.choix([ivy], tueur="Haze"))
        self.assertIsNone(self.choix([ivy], tueur="Ivy", seconde=60))
        self.assertIsNone(self.choix([ivy]))  # un fait inconnu ne correspond jamais

    def test_erreur_principale_d_abord(self):
        nombre = regle("Compte les ennemis", ["inferiorite"])
        structure = regle("Frappe", ["structures"], [{"structures": [0, 0], "minute": [12, None]}])
        self.assertEqual(self.choix([structure, nombre], allies=0, ennemis=3, structures=0), "Compte les ennemis")

    def test_varie(self):
        a, b = regle("A", ["inferiorite"]), regle("B", ["inferiorite"])
        self.assertEqual(self.choix([a, b], allies=0, ennemis=3), "A")
        self.assertEqual(self.choix([a, b], ["A"], allies=0, ennemis=3), "B")

    def test_heros_et_lane(self):
        faits = {"seconde": 1200, "heros": "Violet", "allies": 0, "ennemis": 3}
        erreurs = moteur.points(faits)
        paradox = onglet(regle("P", ["inferiorite"]), nom="paradox", heros=True, titre="Paradox")
        self.assertIsNone(moteur.choisir([paradox], faits, erreurs))
        self.assertIsNone(moteur.choisir([onglet(regle("L", ["inferiorite"]), nom="lane")], faits, erreurs))

    def test_conditions_refusees(self):
        for faux in ({}, [], [{}], [{"inconnu": True}], [{"minute": 8}], [{"minute": [None, None]}],
                     [{"minute": ["8", None]}], [{"chez_eux": 1}], [{"tueur": "Ivy"}], [{"tueur": []}]):
            with self.assertRaises(ValueError, msg=faux):
                moteur.verifier(faux)

    def test_regles_livrees(self):
        """Chaque conseil publié a un schéma, et ses conditions sont valides."""
        for f in (ICI / "notes" / "regles").glob("*.json"):
            for r in compagnon.regles_valides(f.read_bytes()):
                self.assertTrue(r.get("schema") and r.get("groupe"), r["titre"])
            for r in json.loads(f.read_text(encoding="utf-8")):
                if "quand" in r:
                    moteur.verifier(r["quand"])


class Relire(unittest.TestCase):
    def test_le_direct_complete_l_apres_partie(self):
        """Une mort vue en direct et la même dans l'analyse, à deux secondes près, n'en font qu'une."""
        with tempfile.TemporaryDirectory() as d:
            m = compagnon.Memoire(Path(d) / "coach.db")
            m.ecrire("direct-7", [{"seconde": 902, "souls": 5000, "valeur": 20000, "allies": None}])
            u = compagnon.Compagnon({"heros": ["Paradox"], "ia": {}}, {}, m, Path(d))
            mort = {"seconde": 900, "temps": "15:00", "tueur": "Haze", "carte": [.5, .9], "autour": [],
                    "faits": {"seconde": 900, "allies": 0, "ennemis": 3, "chez_eux": False, "duree": 200}}
            p = u.relire({"id": 7, "heros": "Paradox", "sud": True, "mesures": {}, "morts": [mort]}, [])
            m.base.close()
        self.assertEqual([q["titre"] for q in p["morts"][0]["points"]][0], "Seul contre 3")
        self.assertIn("souls non dépensées", p["morts"][0]["points"][1]["titre"])
        self.assertEqual(p["morts"][0]["lieu"], "dans ta base")


if __name__ == "__main__":
    unittest.main()
