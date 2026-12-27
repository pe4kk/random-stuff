"""Tests de la partie en direct, sans réseau ni fenêtre : python -m unittest"""
import contextlib
import io
import json
import os
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

import coach
import compagnon
import direct
import moteur

MOI, DEBUT = 42, 60


class Fichiers(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.d = Path(d.name)


class LeJournal(Fichiers):
    def setUp(self):
        super().setUp()
        self.f = self.d / "console.log"

    def ecrire(self, texte, mode="ab"):
        with self.f.open(mode) as f:
            f.write(texte)

    def test_partie_en_cours(self):
        self.ecrire(b"vieux\n")
        j = direct.Journal(self.f)
        self.assertIsNone(j.lire())
        self.ecrire(b"12/26 Lobby 99 for Match 1234 crea")  # ligne coupée en plein milieu
        self.assertIsNone(j.lire())
        self.ecrire(b"ted\r\n\xff\xfe bruit\r\n")
        self.assertEqual(j.lire(), 1234)
        self.ecrire(b"Lobby 98 for Match 1200 destroyed\n")  # une autre partie
        self.assertEqual(j.lire(), 1234)
        self.ecrire(b"Lobby 99 for Match 1234 destroyed\n")
        self.assertIsNone(j.lire())

    def test_demarre_apres_le_jeu(self):
        self.ecrire(b"Lobby 1 for Match 5 created\nLobby 1 for Match 5 destroyed\nLobby 2 for Match 6 created\n")
        self.assertEqual(direct.Journal(self.f).lire(), 6)
        os.utime(self.f, (time.time() - 3600,) * 2)  # le jeu ne tourne plus depuis longtemps
        self.assertIsNone(direct.Journal(self.f).lire())

    def test_journal_recommence_ou_absent(self):
        j = direct.Journal(self.f)
        self.assertIsNone(j.lire())
        self.ecrire(b"x" * 100 + b"\nLobby 1 for Match 5 created\n")
        self.assertEqual(j.lire(), 5)
        self.ecrire(b"debut\n", "wb")
        self.assertIsNone(j.lire())

    def test_jeu_sur_un_autre_disque(self):
        jeu = self.d / "D" / "steamapps" / "common" / "Deadlock" / "game" / "citadel"
        jeu.mkdir(parents=True)
        (self.d / "S" / "steamapps").mkdir(parents=True)
        (self.d / "S" / "steamapps" / "libraryfolders.vdf").write_text(
            '"0" { "path" "%s" }' % str(self.d / "D").replace("\\", "\\\\"))
        self.assertEqual(direct.trouver_journal(self.d / "S"), jeu / "console.log")
        self.assertIsNone(direct.trouver_journal(None))


class UnePartie:
    """Joueur 1 : moi. 2 : mon allié. 3 et 4 : les ennemis, dont la base est au nord."""
    def __init__(self):
        self.s = direct.Suivi(MOI)
        self.s.recevoir("debut", {"tick": 1, "debut": DEBUT})
        self.morts = []
        self.metres = {1: (0, 100), 2: (0, -100), 3: (0, 110), 4: (0, 105)}
        self.etat = {i: {"valeur": 5000, "structures": 0, "kills": 0, "assists": 0, "vivant": True, "souls": 0,
                         "ultime": True, "ultime_fin": 9e9, "vie": 1000} for i in self.metres}

    def avancer(self, de, a):
        for t in range(de, a):
            for i, e in sorted(self.etat.items(), reverse=True):  # moi en dernier
                x, y = (32768 + m * 39.37 for m in self.metres[i])
                self.s.recevoir("pions", {"tick": t * 64, "id": 100 + i, "cx": int(x // 512), "x": x % 512,
                                          "cy": int(y // 512), "y": y % 512, "vie": e["vie"], "vie_max": 1000,
                                          "mort": e.get("mort", 0)})
                self.s.recevoir("joueurs", {"tick": t * 64, "id": i, "steam": direct.STEAM64 + (MOI if i == 1 else i),
                                            "equipe": 2 if i < 3 else 3, "pion": (7 << 14) + 100 + i, "heros": i, **e})
                self.morts += self.s.nouvelles_morts()  # à tout moment, même au milieu d'un relevé

    def mourir(self, t, annoncee=True):
        """Meurt une demi-seconde avant le relevé t."""
        self.etat[1] |= {"vivant": False, "vie": 0, "mort": t - 0.5}
        if annoncee:
            self.s.recevoir("kills", {"tick": t * 64 - 32, "victime": 101, "tueur": 103})
        self.avancer(t, t + 12)


class Morts(unittest.TestCase):
    def setUp(self):
        self.p = UnePartie()

    def titres(self):
        return [q["titre"] for q in moteur.points(self.p.morts[-1]["faits"])]

    def test_seul_chez_eux_avec_des_souls(self):
        self.p.etat[1]["souls"] = 1800
        self.p.avancer(700, 760)
        self.p.mourir(760)
        m, = self.p.morts
        self.assertEqual((m["temps"], m["tueur"], m["faits"]["allies"], m["faits"]["ennemis"]), ("11:39", 3, 0, 2))
        self.assertEqual(self.titres(), ["Seul contre 2 chez eux", "1\u202f800 souls non dépensées"])
        self.assertLess(m["carte"][1], 0.5)  # moitié nord de la carte

    def test_ultime_pret_et_vie_basse(self):
        self.p.etat[1] |= {"ultime_fin": 700, "vie": 300}
        self.p.metres[2] = (0, 100)
        self.p.avancer(700, 760)
        self.p.mourir(760)
        self.assertEqual(self.titres(), ["Déjà à 30 % de vie", "Ton ultime était prêt"])

    def test_renaissance_et_fin_de_partie_ne_comptent_pas(self):
        self.p.avancer(700, 760)
        self.p.mourir(760, annoncee=False)
        self.assertEqual(self.p.morts, [])
        self.p.etat[1] |= {"vivant": True, "vie": 1000}
        self.p.avancer(772, 780)
        self.p.mourir(780)
        self.assertEqual(self.p.morts[0]["faits"]["duree"], 80)  # la vie d'avant la renaissance compte
        self.assertNotIn("retour", " ".join(self.titres()))

    def test_entre_deux_morts(self):
        self.p.metres[2] = (0, 100)
        self.p.avancer(700, 760)
        self.p.mourir(760)
        self.p.etat[1] |= {"vivant": True, "vie": 1000}
        self.p.avancer(772, 780)
        self.p.etat[2] |= {"valeur": 9000, "kills": 5}
        self.p.etat[1] |= {"valeur": 5500}
        self.p.avancer(780, 1100)
        self.p.mourir(1100)
        self.assertEqual(self.p.morts[1]["gains"], {"valeur": 500, "structures": 0, "kills": 0, "assists": 0})
        self.assertEqual(self.titres(), ["92 souls par minute", "5 kills de ton équipe, 0 avec toi",
                                         "Aucune structure frappée en 5 min"])
        self.p.etat[1] |= {"vivant": True, "vie": 1000}
        self.p.avancer(1112, 1120)
        self.p.mourir(1120)
        self.assertEqual(self.titres(), ["Mort 10 s après ton retour"])

    def test_donnees_deja_recues_avant_une_coupure(self):
        self.p.avancer(700, 760)
        self.p.mourir(760)
        self.p.avancer(740, 772)
        self.assertEqual(len(self.p.morts), 1)

    def test_positions_en_panne(self):
        self.p.s.lieux.clear()
        with mock.patch.object(self.p.s, "_ou", lambda *a: None):
            self.p.avancer(700, 760)
            self.p.mourir(760)
        self.assertEqual((self.p.morts[0]["faits"]["allies"], self.p.morts[0]["carte"]), (None, None))


class Orchestre(Fichiers):
    def test_du_journal_a_la_pop_up(self):
        f = self.d / "console.log"
        f.write_text("Lobby 1 for Match 77 created\n")
        vues = []
        d = direct.Direct({"journal": str(f)}, lambda: None, lambda: MOI, lambda m: vues.append(m) or m)
        p = UnePartie()

        class Fausse:
            def __init__(self, partie, suivi):
                self.partie, self.suivi, self.recu = partie, p.s, 1
                self.fin, self.verrou = direct.threading.Event(), contextlib.nullcontext()
        with mock.patch.object(direct, "Diffusion", Fausse), contextlib.redirect_stdout(io.StringIO()):
            d.tour()
            self.assertEqual((vues, d.etat["message"]), ([None], "Partie suivie en direct"))
            p.avancer(700, 760)
            with mock.patch.object(p.s, "nouvelles_morts", lambda tout=False: []):
                p.mourir(760)
            d.tour()
            self.assertEqual([m["numero"] for m in vues[1:]], [1])
            with f.open("a") as j:
                j.write("Lobby 1 for Match 77 destroyed\n")
            d.tour()
        self.assertIsNone(d.diffusion)
        self.assertEqual(len(d.etat["morts"]), 1)  # reste visible après la partie

    def test_aide_sans_journal(self):
        d = direct.Direct({"journal": str(self.d / "absent.log")}, lambda: None, lambda: MOI, print)
        d.tour()
        self.assertIn("-condebug", d.etat["message"])

    def test_lecture_de_la_diffusion(self):
        lignes = [b": ping\n", b"event: status\n", b'data: {"message":"attente"}\n',
                  b'data: {"tick":64,"debut":60}\n', b'data: {"status":500,"error":"oups"}\n']
        s = direct.Suivi(MOI)
        with mock.patch.object(direct.threading, "Thread"):
            d = direct.Diffusion(77, s)
        with mock.patch.object(direct.urllib.request, "urlopen", lambda *a, **k: contextlib.nullcontext(lignes)), \
                contextlib.redirect_stdout(io.StringIO()) as sortie:
            d._lire("debut")
        self.assertEqual((s.debut, d.recu), (60, 1))
        self.assertIn("oups", sortie.getvalue())

    def test_pop_up_avec_noms_et_conseil(self):
        regle = {"titre": "Reste groupé", "quoi_faire": "q", "erreur": "e", "pour": ["isolee"],
                 "sources": [{"titre": "V", "video": "abc-_FGHIJ1", "seconde": 12}]}
        (self.d / "macro.json").write_text(json.dumps([regle]), encoding="utf-8")
        c = compagnon.Compagnon({"heros": ["Paradox"], "ia": {}}, {}, None, self.d)
        c.noms = {1: "Paradox", 3: "Haze"}
        p = UnePartie()
        p.avancer(700, 760)
        p.mourir(760)
        with mock.patch.object(coach, "DONNEES", self.d), mock.patch.object(direct, "montrer") as montrer:
            m = c.prevenir(p.morts[0])
            c.prevenir(None)
        affiche = montrer.call_args_list[0].args[0]
        self.assertEqual(affiche["titre"], "11:39, tué par Haze")
        self.assertEqual(affiche["pied"], "Reste groupé")
        self.assertEqual((m["tueur"], m["conseil"]["onglet"]), ("Haze", "macro"))

    def test_objets_cites(self):
        objets = {"Metal Skin": ["upgrade", "u"], "Pulse Grenade": ["ability", "v"], "Skin": ["upgrade", "w"]}
        r = {"titre": "Pulse Grenades d'abord", "quoi_faire": "Puis Metal Skins, pas Metal Skinned", "erreur": "e"}
        self.assertEqual([o[0] for o in compagnon.cites(r, {k: v for k, v in objets.items() if k != "Skin"})],
                         ["Pulse Grenade", "Metal Skin"])


if __name__ == "__main__":
    unittest.main()
