"""python -m unittest : analyse, objectif, boucle et page, sans réseau, ni Steam, ni Windows."""
import http.client
import io
import json
import os
import sqlite3
import tempfile
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest import mock

import analyse as a
import coach
import compagnon as c
import installation

NOMS = {1: "Haze", 10: "Paradox"}
BASE_AMIE, BASE_ENNEMIE = 0, 400  # mètres, sur un axe
DUREE = 1300


def joueur(place, equipe, metres, morts=(), degats=100, **k):
    """Part de sa base, puis reste immobile à `metres` de l'origine."""
    return {"account_id": 100 + place, "player_slot": place, "team": equipe, "hero_id": 10 if place == 1 else 1,
            "kills": 1, "deaths": len(morts), "assists": 2, "death_details": list(morts), "metres": metres,
            "stats": [{"time_stamp_s": t, "net_worth": place * t, "boss_damage": degats, "player_damage": 50}
                      for t in (180, 600, 1200, DUREE)], **k}


def mort(t, tueur=7, duree=20, metres=300):
    return {"game_time_s": t, "death_duration_s": duree, "killer_player_slot": tueur,
            "death_pos": {"x": metres * a.UNITES_PAR_METRE, "y": 0, "z": 0}}


def trajet(j, retard=0):
    """Relevé i = seconde i, plus `retard` ; à la mort, la vie tombe à 0 et la position aussi."""
    depart = BASE_AMIE if j["team"] == 0 else BASE_ENNEMIE
    x, vie = [], []
    for i in range(DUREE + retard):
        t = i - retard
        mort_ici = any(m["game_time_s"] <= t < m["game_time_s"] + m["death_duration_s"] for m in j["death_details"])
        metres = 0 if mort_ici else depart if t < 60 else j["metres"](t) if callable(j["metres"]) else j["metres"]
        x.append(round(metres * a.UNITES_PAR_METRE))
        vie.append(0 if mort_ici else 100)
    return {"player_slot": j["player_slot"], "x_min": 0, "x_max": 20000, "y_min": 0, "y_max": 20000,
            "x_pos": x, "y_pos": [0] * len(x), "health": vie}


def partie(joueurs, identifiant=5, debut=1000, trajets=True, retards=None, **k):
    # Un joueur de chaque équipe reste à sa base : elles sont ainsi toujours connues.
    joueurs = [*joueurs, joueur(5, 0, BASE_AMIE), joueur(12, 1, BASE_ENNEMIE)]
    return {"match_info": {
        "match_id": identifiant, "start_time": debut, "duration_s": DUREE, "winning_team": 0, "game_mode": 1,
        "match_mode": 1, "players": joueurs, "match_paths": {"interval_s": 1.0, "x_resolution": 20000,
        "y_resolution": 20000, "paths": [trajet(j, (retards or {}).get(j["player_slot"], 0)) for j in joueurs]}
        if trajets else None, **k}}


def analyser(p):
    return a.analyser(p, 101, NOMS)


class Analyse(unittest.TestCase):
    def erreurs(self, morts, *autres, **k):
        moi = joueur(1, 0, k.pop("metres", 300), morts)
        return [m["erreurs"] for m in analyser(partie([moi, *autres], **k))["morts"]]

    def test_seul_ou_accompagne(self):
        ennemi = joueur(7, 1, 310)
        self.assertEqual(self.erreurs([mort(900)], ennemi), [["isolee"]])
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 280), ennemi), [[]])
        self.assertEqual(self.erreurs([mort(300)], ennemi), [[]])  # phase de lane

    def test_seul_chez_soi_n_est_pas_une_erreur(self):
        self.assertEqual(self.erreurs([mort(900, metres=100)], joueur(7, 1, 110), metres=100), [[]])

    def test_au_milieu_on_n_est_chez_personne(self):
        for metres, attendu in ((210, []), (260, ["isolee"])):  # les bases sont à 0 et 400 m
            self.assertEqual(self.erreurs([mort(900, metres=metres)], joueur(7, 1, metres + 5), metres=metres), [attendu])

    def test_avance_de_l_equipe(self):
        b = analyser(partie([joueur(1, 0, 300)]))  # la valeur vaut place × temps : 1 et 5 contre 12
        self.assertEqual(b["avances"][0], [180, (1 + 5 - 12) * 180])

    def test_allie_mort_ne_compte_pas(self):
        self.assertEqual(self.erreurs([mort(900)], joueur(2, 0, 280, [mort(890, metres=280)]), joueur(7, 1, 310)),
                         [["isolee"]])

    def test_inferiorite_et_tueur_lointain(self):
        proches = [joueur(2, 0, 280), joueur(8, 1, 305), joueur(9, 1, 305)]
        self.assertEqual(self.erreurs([mort(900)], *proches, joueur(7, 1, 360)), [["inferiorite"]])
        self.assertEqual(self.erreurs([mort(900)], *proches, joueur(6, 1, 360)), [[]])

    def test_morts_enchainees(self):
        self.assertEqual(self.erreurs([mort(600), mort(700), mort(900)], joueur(2, 0, 280)), [[], ["enchainee"], []])

    def test_trajet_en_retard_recale(self):
        """Audit : le trajet d'un allié a 40 s de retard ; ses morts permettent de le recaler."""
        def approche(t):
            return 280 if t >= 880 else 100
        allie = joueur(2, 0, approche, [mort(700, metres=100)])
        self.assertEqual(self.erreurs([mort(900)], allie, joueur(7, 1, 310)), [[]])
        self.assertEqual(self.erreurs([mort(900)], allie, joueur(7, 1, 310), retards={2: 40}), [[]])

    def test_modes_speciaux_non_comptes(self):
        moi = joueur(1, 0, 300)
        self.assertTrue(analyser(partie([moi]))["comptee"])
        for k in ({"game_mode": 4}, {"match_mode": 3}, {"not_scored": True}, {"trajets": False}):
            self.assertFalse(analyser(partie([moi], **k))["comptee"], k)
        self.assertFalse(analyser(partie([{**moi, "abandon_match_time_s": 500}]))["comptee"])

    def test_mesures(self):
        b = analyser(partie([joueur(1, 0, 300, degats=900), joueur(2, 0, 280, degats=300)]))
        self.assertEqual(b["mesures"]["structures"], [900, 200])  # l'allié resté à la base fait 100
        self.assertEqual((b["heros"], b["victoire"], b["kda"], b["duree"]), ("Paradox", True, [1, 0, 2], "21:40"))
        with self.assertRaises(coach.Erreur):
            a.analyser(partie([joueur(1, 0, 0)]), 999, NOMS)

    def test_faits_d_une_mort(self):
        m = analyser(partie([joueur(1, 0, 300, [mort(900)]), joueur(2, 0, 280), joueur(7, 1, 310)]))["morts"][0]
        self.assertEqual(m["faits"], {"seconde": 900, "allies": 1, "ennemis": 1, "chez_eux": True, "duree": 900,
                                      "revenu": False, "vie": 100})
        self.assertEqual(sorted((h, allie) for h, allie, *_ in m["autour"]), [("Haze", False), ("Haze", True)])

    def test_degats_subis(self):
        def recu(source, degats, cible=1):
            return {"source_details_index": source, "damage_to_players": [{"target_player_slot": cible, "damage": [0, degats]}]}
        matrice = {"source_details": {"stat_type": [0, 0, 0, 1, 0], "source_name": ["Bullet", "Ability", "bombe", "bombe", "bombe_crit"]},
                   "damage_dealers": [{"dealer_player_slot": 7, "damage_sources": [
                       recu(0, 300), recu(1, 100), recu(2, 70), recu(3, 999), recu(4, 30), recu(0, 50, cible=2)]},
                       {"damage_sources": [recu(0, 500)]}]}  # sans numéro de joueur : un sbire
        b = analyser(partie([joueur(1, 0, 300), joueur(7, 1, 310)], damage_matrix=matrice))
        self.assertEqual(b["degats_subis"], {"genres": {"armes": 300, "competences": 100, "melee": 0},
                                             "sources": [["Haze", "bombe", 100]]})
        self.assertIsNone(analyser(partie([joueur(1, 0, 300)]))["degats_subis"])

    def test_origine_des_souls(self):
        moi, allie = joueur(1, 0, 300), joueur(2, 0, 280)
        moi["stats"][-1] |= {"gold_neutral_creep": 500, "gold_neutral_creep_orbs": 100}
        allie["stats"][-1] |= {"gold_neutral_creep": 1000}
        self.assertEqual(analyser(partie([moi, allie]))["souls"]["jungle"], [600, 500])  # l'autre allié n'a rien

    def test_lane_comparee_aux_adversaires_directs(self):
        lane = [joueur(1, 0, 300, assigned_lane=1), joueur(2, 0, 300, assigned_lane=1),
                joueur(7, 1, 310, assigned_lane=1), joueur(9, 1, 310, assigned_lane=4)]
        self.assertEqual(analyser(partie(lane))["mesures"]["souls9"], [180, 7 * 180])

    def test_revue_seulement_ce_qui_a_manque(self):
        self.assertEqual(a.revue({"structures": [1000, 4000], "degats": [900, 1000], "souls20": [700, 1000],
                                  "isolee": [1, 0.2], "enchainee": [4, 1], "morts": [9, 1]}),
                         ["structures", "enchainee", "souls20"])

    def test_tournant_de_la_defaite(self):
        moi = joueur(1, 0, 300, [mort(1000)])
        moi["stats"] = [{"time_stamp_s": t, "net_worth": n} for t, n in ((180, 1000), (600, 90000), (1200, 100))]
        t = analyser(partie([moi], winning_team=1,
                            objectives=[{"team": 0, "team_objective_id": 6, "destroyed_time_s": 1100},
                                        {"team": 0, "team_objective_id": 5, "destroyed_time_s": 0},
                                        {"team": 1, "team_objective_id": 7, "destroyed_time_s": 1100}]))["tournant"]
        self.assertEqual((t["debut"], t["fin"], t["mes_morts"], t["perdus"]), ("10:00", "20:00", ["16:40"], ["Walker"]))
        self.assertIsNone(analyser(partie([moi]))["tournant"])  # victoire


def bilan(date, isolee=0, enchainee=0, structures=(100, 100), **k):
    return {"id": date, "date": date, "comptee": True, "heros": "Paradox", "victoire": True, "kda": [1, 1, 1],
            "duree": "30:00", "tournant": None, "morts": [], "mesures": {
                "isolee": [isolee, 1], "inferiorite": [0, 1], "enchainee": [enchainee, 1],
                "structures": list(structures)}, **k}


class Objectif(unittest.TestCase):
    def test_il_faut_trois_parties(self):
        self.assertIsNone(a.nouvel_objectif([bilan(1, 4), bilan(2, 4)]))

    def test_peu_d_erreurs_pas_d_objectif_impossible(self):
        """Audit : avec 0,2 mort isolée par partie, l'objectif devenait « ne jamais mourir seul »."""
        self.assertIsNone(a.nouvel_objectif([bilan(1, 1), *[bilan(i) for i in range(2, 6)]]))

    def test_point_faible_net_prioritaire(self):
        parties = [bilan(i, 1 + i % 2, structures=(50 + i, 200)) for i in range(20)]
        o = a.nouvel_objectif(parties)
        self.assertEqual((o["axe"], o["cible"], o["habitude"]), ("structures", 1, 0))
        self.assertEqual(a.profil(parties)["structures"]["avis"], "faible")

    def test_cinq_parties_puis_resultat(self):
        """Audit : la 5e case ne s'affichait jamais et le résultat était perdu."""
        parties = [bilan(i, 3) for i in range(1, 5)]
        o, dernier = a.mettre_a_jour(parties, None, None)
        self.assertEqual((o["axe"], o["cible"], dernier), ("isolee", 10, None))
        parties += [bilan(i, 1) for i in range(5, 9)]
        self.assertEqual(a.mettre_a_jour(parties, o, None), (o, None))
        self.assertEqual(len(a.suivre(parties, o)["cases"]), 4)
        parties.append(bilan(9, 1))
        _, dernier = a.mettre_a_jour(parties, o, None)
        self.assertEqual((dernier["total"], dernier["reussi"]), (5, True))


class Boucle(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dossier = Path(tmp.name)
        self.memoire = c.Memoire(":memory:")
        self.addCleanup(self.memoire.base.close)
        config = {"ia": {"modeles": ["m"], "modeles_commentaire": ["m"]}, "heros": ["Paradox"]}
        self.comp = c.Compagnon(config, {"gemini": "k"}, self.memoire, self.dossier)
        self.comp.compte = 101
        self.appels, self.panne = [], None
        for cible in (mock.patch("builtins.print"), mock.patch.object(c, "api", self.api)):
            cible.start()
            self.addCleanup(cible.stop)

    def api(self, chemin, corps=None):
        self.appels.append((chemin, corps))
        if "heroes" in chemin:
            return [{"id": i, "name": n} for i, n in NOMS.items()]
        if "metadata" in chemin:
            if self.panne:
                raise self.panne
            i = int(chemin.split("/")[2])
            return partie([joueur(1, 0, 300, [mort(900)]), joueur(7, 1, 310)], i, i)
        if "match-history" in chemin:
            return [{"match_id": i, "start_time": i} for i in (4, 5, 6)] + [
                {"match_id": 7, "start_time": 7, "game_mode": 4}, {"match_id": 8, "player_match_outcome": 3}, {}]

    def telecharges(self):
        return [x for x, _ in self.appels if "metadata" in x]

    def test_historique_complet_une_seule_fois(self):
        self.assertTrue(self.comp.tour(None, 0, True))
        self.assertFalse(self.comp.tour(None, 0, True))
        self.assertEqual(self.telecharges(), [f"/matches/{i}/metadata" for i in (6, 5, 4)])  # récentes d'abord
        self.assertEqual((self.comp.etat["nombre"], self.comp.etat["objectif"]["axe"]), (3, "isolee"))
        self.assertEqual(self.comp.etat["suivi"]["cases"], [])

    def test_pannes_sans_arret(self):
        """Audit : une réponse coupée ou étrange arrêtait tout le compagnon."""
        for panne in (http.client.IncompleteRead(b""), sqlite3.OperationalError("x"), KeyError("players"),
                      urllib.error.HTTPError("u", 404, "r", {}, None)):
            self.panne = panne
            self.comp.echecs.clear()
            self.comp.tour(None, 0, True)
            self.assertIn("en attente", self.comp.message)
        with mock.patch.object(c, "api", return_value=None):
            self.comp.echecs.clear()
            self.comp.tour(None, 0, True)

    def test_numeros_du_cache_relancent_la_recherche(self):
        """Audit : après un échec, ouvrir la partie dans Deadlock ne servait à rien pendant des heures."""
        self.panne = urllib.error.HTTPError("u", 404, "r", {}, None)
        self.comp.essayer(5)
        self.comp.essayer(5)
        self.assertEqual(len(self.telecharges()), 1)
        self.panne, sels = None, {"match_id": 5, "cluster_id": 1, "metadata_salt": 2}
        self.comp.essayer(5, sels)
        self.assertIn(("/matches/salts", [sels]), self.appels)
        self.assertEqual(self.memoire.connues(101), {5})

    def test_cache_steam(self):
        f = self.dossier / "ab" / "x"
        f.parent.mkdir()
        f.write_bytes(b"\0\1http://replay404.valve.net/1422450/158978192_123456.meta.bz2\0")
        attendu = {158978192: {"match_id": 158978192, "cluster_id": 404, "metadata_salt": 123456}}
        self.assertEqual(c.parties_du_cache(self.dossier, 0), attendu)
        os.utime(f, (1, 1))
        self.assertEqual(c.parties_du_cache(self.dossier, time.time() - 60), {})
        self.assertEqual(c.parties_du_cache(None, 0), {})

    def test_commentaire_rattrape_apres_un_echec(self):
        """Audit : une partie non commentée le restait pour toujours."""
        regle = {"titre": "Groupe-toi", "quoi_faire": "q", "erreur": "e", "sources": []}
        (self.dossier / "general.json").write_text(json.dumps([regle]), encoding="utf-8")
        self.comp.tour(None, 0, True)
        with mock.patch.object(coach.Gemini, "json", side_effect=coach.Indisponible("quota")):
            with self.assertRaises(coach.Indisponible):
                self.comp.commenter_parties(self.memoire)
        with mock.patch.object(coach.Gemini, "json", return_value={"resume": "r", "regle": 1}) as g:
            self.comp.commenter_parties(self.memoire)
            self.comp.commenter_parties(self.memoire)
        self.assertEqual(g.call_count, 3)
        self.comp.publier()
        self.assertEqual([(p["resume"], p["regle"]) for p in self.comp.etat["parties"]], [("r", regle)] * 3)

    def test_sans_cle_la_page_le_dit(self):
        self.comp.cles = {}
        self.comp.lancer_ia()
        self.assertIn("Clé Gemini absente", self.comp.ia)

    def test_page(self):
        self.comp.publier()
        serveur = c.servir(self.comp, 0)
        self.addCleanup(serveur.server_close)
        self.addCleanup(serveur.shutdown)
        racine = f"http://127.0.0.1:{serveur.server_port}"
        self.assertIn(b"<title>Unlock</title>", urllib.request.urlopen(racine).read())
        self.assertEqual(json.load(urllib.request.urlopen(racine + "/etat.json"))["parties"], [])
        for chemin, entetes in (("/cles.toml", {}), ("/etat.json", {"Host": "site-malveillant.com"})):
            with self.assertRaises(urllib.error.HTTPError):
                urllib.request.urlopen(urllib.request.Request(racine + chemin, headers=entetes))


REGLE = {"pour": [], "titre": "Groupe-toi", "quoi_faire": "q", "erreur": "e",
         "sources": [{"titre": "V", "video": "abc-_FGHIJ1", "seconde": 12}]}


class ReglesEnLigne(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dossier = Path(tmp.name) / "regles"
        self.memoire = c.Memoire(Path(tmp.name) / "coach.db")
        self.addCleanup(self.memoire.base.close)
        config = {"ia": {"modeles": ["m"], "modeles_commentaire": ["m"]}, "heros": ["Paradox"]}
        self.comp = c.Compagnon(config, {}, self.memoire, self.dossier)  # sans clé Gemini
        self.reponses, self.demandes = {}, []
        for cible in (mock.patch("builtins.print"), mock.patch.object(c.urllib.request, "urlopen", self.urlopen)):
            cible.start()
            self.addCleanup(cible.stop)

    def urlopen(self, url, timeout=None):
        nom = url.rsplit("/", 1)[1]
        self.demandes.append(nom)
        r = self.reponses.get(nom, urllib.error.HTTPError(url, 404, "absent", {}, None))
        if isinstance(r, Exception):
            raise r
        return io.BytesIO(r if isinstance(r, bytes) else json.dumps(r).encode())

    def actualiser(self):
        self.comp.prochaines_regles = 0
        self.comp.actualiser_regles()

    def en_place(self):
        return {f.name: json.loads(f.read_text(encoding="utf-8")) for f in self.dossier.glob("*")}

    def test_telechargees_puis_gardees_pendant_une_panne(self):
        self.reponses = {"paradox.json": [{**REGLE, "en_trop": 1}], "general.json": [REGLE]}
        self.comp.actualiser_regles()
        self.comp.actualiser_regles()  # trop tôt : pas de nouvelle demande
        self.assertEqual(self.demandes, ["lane.json", "macro.json", "combat.json", "paradox.json", "general.json"])
        attendu = {"paradox.json": [REGLE], "general.json": [REGLE]}
        self.assertEqual(self.en_place(), attendu)
        self.assertEqual(c.regles_pour(self.dossier, "Paradox"), [REGLE])
        for r in (urllib.error.HTTPError("u", 404, "r", {}, None), urllib.error.URLError("x"),
                  http.client.IncompleteRead(b""), b"[" * 100_000, b"\xff", b"<html>", []):
            self.reponses = {"paradox.json": r}
            self.actualiser()
            self.assertEqual(self.en_place(), attendu)
        self.assertTrue(self.memoire.lire("regles_en_ligne"))

    def test_nouvel_essai_rapide_sans_reseau(self):
        self.reponses = {"lane.json": urllib.error.URLError("x")}
        self.actualiser()
        self.assertEqual(self.demandes, ["lane.json"])
        self.assertLess(self.comp.prochaines_regles, time.time() + 600)
        self.assertIsNone(self.memoire.lire("regles_en_ligne"))

    def test_forme_stricte(self):
        source = REGLE["sources"][0]
        mauvaises = [[{**REGLE, "pour": ["inconnu"]}], [{**REGLE, "pour": [[]]}], [{**REGLE, "details": 3}], {}, None, [], [1], [REGLE] * 61, [{**REGLE, "titre": ""}], [{**REGLE, "erreur": 3}],
                     [{**REGLE, "quoi_faire": "x" * 3001}], [{**REGLE, "sources": []}], [{**REGLE, "sources": "x"}],
                     [{k: v for k, v in REGLE.items() if k != "erreur"}], [REGLE, {**REGLE, "sources": [1]}]]
        mauvaises += [[{**REGLE, "sources": [{**source, **k}]}] for k in (
            {"video": "court"}, {"video": "abcdefghij\n"}, {"video": "a&b=cdefghi"}, {"seconde": "12"},
            {"seconde": 1.5}, {"seconde": True}, {"seconde": -1}, {"titre": None})]
        for m in mauvaises:
            with self.assertRaises(ValueError, msg=m):
                c.regles_valides(json.dumps(m).encode())
        with self.assertRaises(ValueError):
            c.regles_valides(json.dumps([REGLE]).encode() + b" " * c.TAILLE_REGLES)

    def test_le_pc_commente_mais_ne_regarde_plus_de_videos(self):
        self.comp.cles = {"gemini": "k"}
        for en_ligne, videos in ((False, 1), (True, 0)):
            if en_ligne:
                self.reponses = {"general.json": [REGLE]}
            self.actualiser()
            with mock.patch.object(self.comp, "commenter_parties", return_value=True) as commenter, \
                    mock.patch.object(self.comp, "nourrir", return_value=0) as nourrir, \
                    mock.patch.object(c, "Memoire", return_value=self.memoire), \
                    mock.patch.object(c.time, "sleep", side_effect=SystemExit):
                self.memoire.ecrire("videos", 0)
                with self.assertRaises(SystemExit):
                    self.comp.tourner_ia()
            self.assertEqual((commenter.call_count, nourrir.call_count), (1, videos))


class Installation(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.racine = Path(tmp.name)
        for cible in (mock.patch.object(coach, "DONNEES", self.racine / "neuf"), mock.patch("builtins.print")):
            cible.start()
            self.addCleanup(cible.stop)

    def ancien(self, nom, fiches, cle=None, fichier="cles.toml"):
        d = self.racine / nom
        (d / "donnees" / "regles").mkdir(parents=True)
        (d / "donnees" / "regles" / "paradox.md").write_text(nom, encoding="utf-8")
        base = coach.ouvrir_base(d / "donnees" / "coach.db")
        base.executemany("INSERT INTO fiches(video) VALUES(?)", [("v",)] * fiches)
        base.commit()
        base.close()
        if cle is not None:
            (d / fichier).write_bytes(f'gemini = " {cle} "  # clé\n'.encode("cp1252"))
        return d

    def test_recupere_cle_et_fiches(self):
        dossiers = [self.ancien("a", 36, "CLE", "cles.toml.txt"), self.ancien("b", 0, ""), self.racine / "absent"]
        coach.recuperer_ancienne_version(dossiers)
        self.assertEqual(coach.lire_cles(coach.DONNEES), {"gemini": "CLE"})
        base = sqlite3.connect(coach.DONNEES / "coach.db")
        self.addCleanup(base.close)
        self.assertEqual(base.execute("SELECT count(*) FROM fiches").fetchone()[0], 36)
        self.assertEqual((coach.DONNEES / "regles" / "paradox.md").read_text(encoding="utf-8"), "a")

    def test_n_ecrase_pas_une_installation(self):
        coach.enregistrer_cles({"gemini": "ACTUELLE"})
        coach.ouvrir_base(coach.DONNEES / "coach.db").close()
        coach.recuperer_ancienne_version([self.ancien("a", 36, "VIEILLE")])
        self.assertEqual(coach.lire_cles(coach.DONNEES), {"gemini": "ACTUELLE"})

    def test_cle_demandee_jusqu_a_ce_qu_elle_marche(self):
        reponses = [coach.CleRefusee("non"), {"ok": True}]
        with mock.patch.object(coach.Gemini, "json", side_effect=reponses), \
                mock.patch("builtins.input", side_effect=["MAUVAISE", ' "BONNE" ']), \
                mock.patch.object(installation.webbrowser, "open"):
            installation.demander_cle({"ia": {"modeles_commentaire": ["m"]}})
        self.assertEqual(coach.lire_cles(coach.DONNEES), {"gemini": "BONNE"})


if __name__ == "__main__":
    unittest.main()
