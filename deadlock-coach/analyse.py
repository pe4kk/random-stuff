"""Analyse d'une partie de Deadlock, sans réseau ni fichier : des données en entrée, un bilan en sortie."""
import bisect
import math
import statistics

from coach import Erreur, horodatage

VERSION = 6               # à augmenter quand les calculs changent : les parties sont alors refaites
UNITES_PAR_METRE = 39.37  # le moteur Source compte en pouces
CARTE = 10752             # rayon de la carte, en unités du jeu
RAYON = 35                # mètres : 90 % des tueurs sont plus près que ça
MILIEU = 0.16          # au milieu de la carte, on n\'est chez personne : ni avancé, ni à l\'abri
FIN_DE_LANE = 8 * 60
BILAN_DE_LANE = 9 * 60    # Valve fait un relevé à cette minute
MORTS = ("isolee", "inferiorite", "enchainee")
MESURES = {  # nom : vrai si plus haut veut dire mieux
    "isolee": False, "inferiorite": False, "enchainee": False, "morts": False,
    "structures": True, "degats": True, "participation": True, "souls20": True,
    "souls9": True, "sbires9": True, "morts9": False,
}
FACE_A_FACE = ("souls9", "sbires9", "morts9")  # comparées aux adversaires de la lane, pas aux coéquipiers


def sur_carte(x, y):
    """Position sur l'image de la carte : [part depuis la gauche, part depuis le haut]."""
    return [round(min(1, max(0, (x / CARTE + 1) / 2)), 4), round(min(1, max(0, (1 - y / CARTE) / 2)), 4)]


class Trajets:
    """Position de chaque joueur au fil de la partie.

    Le relevé i ne correspond pas toujours à la seconde i : un trajet peut prendre du retard.
    On le recale sur les morts, datées par ailleurs, qui se voient comme une chute de la vie à 0.
    """
    def __init__(self, info):
        d = info.get("match_paths") or {}
        self.pas = d.get("interval_s") or 1
        self.rx, self.ry = d.get("x_resolution") or 1, d.get("y_resolution") or 1
        self.trajets = {t["player_slot"]: t for t in d.get("paths") or []}
        self.reperes = {}
        for j in info["players"]:
            t = self.trajets.get(j["player_slot"])
            if t:
                self.reperes[j["player_slot"]] = self._recaler(t, j, info.get("duration_s", 0))

    def _brut(self, t, i):
        if not 0 <= i < min(len(t["x_pos"]), len(t["y_pos"])):
            return None
        return (t["x_min"] + t["x_pos"][i] / self.rx * (t["x_max"] - t["x_min"]),
                t["y_min"] + t["y_pos"][i] / self.ry * (t["y_max"] - t["y_min"]))

    def _recaler(self, t, joueur, duree):
        vie = t.get("health") or []
        chutes = [i for i in range(1, len(vie)) if vie[i] == 0 and vie[i - 1] > 0]
        surplus = max(0, len(t["x_pos"]) - int(duree / self.pas))
        reperes = []
        for m in sorted(joueur.get("death_details") or [], key=lambda m: m["game_time_s"]):
            if not m.get("death_pos"):
                continue
            attendu, lieu = m["game_time_s"] / self.pas, (m["death_pos"]["x"], m["death_pos"]["y"])
            retards = [i - attendu for i in chutes if -2 <= i - attendu <= surplus + 3
                       and (p := self._brut(t, i - 1)) and math.dist(p, lieu) < 12 * UNITES_PAR_METRE]
            retards = [r for r in retards if not reperes or r >= reperes[-1][1] - 1]
            if retards:
                reperes.append((m["game_time_s"], min(retards)))
        if not reperes or reperes[0][1] > 1:
            reperes.insert(0, (0, 1))
        return reperes

    def vie(self, joueur, instant):
        """Part de vie à cet instant, en %."""
        t = self.trajets.get(joueur)
        i = self._indice(joueur, instant) if t else -1
        return t["health"][i] if t and 0 <= i < len(t.get("health") or []) else None

    def position(self, joueur, instant):
        t = self.trajets.get(joueur)
        return self._brut(t, self._indice(joueur, instant)) if t else None

    def _indice(self, joueur, instant):
        r = self.reperes[joueur]
        k = bisect.bisect([a for a, _ in r], instant)
        proche = min(r[max(0, k - 1):k + 1], key=lambda a: abs(a[0] - instant))
        return round(instant / self.pas + proche[1]) - 1


def en_vie(joueur, instant):
    return not any(m["game_time_s"] <= instant < m["game_time_s"] + (m.get("death_duration_s") or 0)
                   for m in joueur.get("death_details") or [])


def releve(joueur, instant, champ="net_worth"):
    """Dernière valeur connue avant cet instant (Valve fait un relevé toutes les 3 à 5 minutes)."""
    r = [s for s in joueur.get("stats") or [] if s["time_stamp_s"] <= instant]
    return (r[-1].get(champ) or 0) if r else 0


def bases(joueurs, trajets):
    """Position de départ de chaque équipe."""
    lieux = {}
    for equipe in {j["team"] for j in joueurs}:
        p = [q for j in joueurs if j["team"] == equipe and (q := trajets.position(j["player_slot"], 3))]
        if p:
            lieux[equipe] = (statistics.median(x for x, _ in p), statistics.median(y for _, y in p))
    return lieux


def morts_de(moi, joueurs, trajets, lieux):
    par_place = {j["player_slot"]: j for j in joueurs}
    morts, retour = [], None
    for m in sorted(moi.get("death_details") or [], key=lambda m: m["game_time_s"]):
        t = m["game_time_s"]
        tueur = par_place.get(m.get("killer_player_slot"))
        ici = (m["death_pos"]["x"], m["death_pos"]["y"]) if m.get("death_pos") else None
        allies = ennemis = avance = None
        autour = []
        if ici and trajets.trajets:
            allies = ennemis = 0
            for j in joueurs:
                p = trajets.position(j["player_slot"], t)
                if j is moi or not p or not en_vie(j, t):
                    continue
                proche = math.dist(ici, p) <= RAYON * UNITES_PAR_METRE
                if math.dist(ici, p) <= 2 * RAYON * UNITES_PAR_METRE:
                    autour.append([j["hero_id"], j["team"] == moi["team"], *sur_carte(*p)])
                if j["team"] == moi["team"]:
                    allies += proche
                else:
                    ennemis += proche or j is tueur  # un tueur lointain compte aussi
            adverses = [l for e, l in lieux.items() if e != moi["team"]]
            if moi["team"] in lieux and adverses:
                a, b = lieux[moi["team"]], adverses[0]
                avance = math.dist(ici, a) - math.dist(ici, b) > MILIEU * math.dist(a, b)
        erreurs = []
        if t >= FIN_DE_LANE and allies is not None:
            if allies == 0 and avance:  # seul de son côté de la carte, mourir n'est pas plus fréquent
                erreurs.append("isolee")
            if ennemis > allies + 1:
                erreurs.append("inferiorite")
        if retour is not None and t - retour < 90:
            erreurs.append("enchainee")
        duree = t - (retour or 0)
        retour_avant, retour = retour is not None, t + (m.get("death_duration_s") or 0)
        morts.append({"seconde": t, "allies": allies, "ennemis": ennemis, "avance": avance,
                      "carte": sur_carte(*ici) if ici else None, "autour": autour,
                      "tueur": tueur["hero_id"] if tueur else None, "erreurs": erreurs,
                      "faits": {"seconde": t, "allies": allies, "ennemis": ennemis, "chez_eux": avance,
                                "duree": duree, "revenu": retour_avant,
                                "vie": trajets.vie(moi["player_slot"], t - 15) if duree > 15 else None}})
    return morts


GENRES = {"Bullet": "armes", "Ability": "competences", "Melee": "melee"}


def degats_subis(info, place, noms):
    """D'où viennent les dégâts reçus des héros ennemis : par genre, puis les trois pires sources."""
    d = info.get("damage_matrix") or {}
    details = d.get("source_details") or {}
    heros = {j["player_slot"]: j["hero_id"] for j in info["players"] if j["player_slot"] != place}
    genres, sources = dict.fromkeys(GENRES.values(), 0), {}
    for donneur in d.get("damage_dealers") or []:
        qui = donneur.get("dealer_player_slot")
        for s in donneur.get("damage_sources") or []:
            i = s["source_details_index"]
            if qui not in heros or details["stat_type"][i] != 0:  # 0 : dégâts reçus par la cible
                continue
            recus = sum(c["damage"][-1] for c in s["damage_to_players"]
                        if c["target_player_slot"] == place and c["damage"])
            nom = details["source_name"][i]
            if nom in GENRES:
                genres[GENRES[nom]] += recus
            elif nom[:1].islower() and recus:
                cle = heros[qui], nom.removesuffix("_crit")
                sources[cle] = sources.get(cle, 0) + recus
    if not sum(genres.values()):
        return None
    pires = sorted(sources.items(), key=lambda s: -s[1])[:3]
    return {"genres": genres, "sources": [[noms.get(h, "?"), nom, n] for (h, nom), n in pires]}


ORIGINES = {"sbires": ("gold_lane_creep", "gold_lane_creep_orbs", "gold_denied"),
            "jungle": ("gold_neutral_creep", "gold_neutral_creep_orbs"), "caisses": ("gold_treasure",),
            "kills": ("gold_player", "gold_player_orbs"), "structures": ("gold_boss", "gold_boss_orb")}


def origine_des_souls(joueur):
    fin = (joueur.get("stats") or [{}])[-1]
    return {k: sum(fin.get(c) or 0 for c in champs) for k, champs in ORIGINES.items()}


def nom_objectif(numero):
    if numero in (0, 9):
        return "Patron"
    if 1 <= numero <= 4:
        return "Guardian"
    if 5 <= numero <= 8:
        return "Walker"
    return "Shrine" if numero in (10, 11) else "Base Guardian"


def avances(info, moi):
    """[instant, souls de ton équipe moins souls de la leur], à chaque relevé."""
    return [[t, sum(releve(j, t) * (1 if j["team"] == moi["team"] else -1) for j in info["players"])]
            for t in (s["time_stamp_s"] for s in moi.get("stats") or [])]


def tournant(info, moi, morts):
    """Le moment où l'avance de souls a le plus chuté, et ce qui s'y est passé."""
    releves = avances(info, moi)
    if len(releves) < 2:
        return None
    instants, ecarts = zip(*releves)
    k = min(range(1, len(instants)), key=lambda k: ecarts[k] - ecarts[k - 1])
    if ecarts[k] >= ecarts[k - 1]:
        return None
    debut, fin = instants[k - 1], instants[k]

    def dedans(t):
        return debut < (t or 0) <= fin
    return {
        "debut": horodatage(debut), "fin": horodatage(fin), "avant": ecarts[k - 1], "apres": ecarts[k],
        "avance_max": max(ecarts),
        "mes_morts": [horodatage(m["seconde"]) for m in morts if dedans(m["seconde"])],
        "mes_morts_seul": sum(m["allies"] == 0 for m in morts if dedans(m["seconde"])),
        "morts_equipe": sum(dedans(m["game_time_s"]) for j in info["players"] if j["team"] == moi["team"]
                            for m in j.get("death_details") or []),
        "perdus": [nom_objectif(o["team_objective_id"]) for o in
                   sorted(info.get("objectives") or [], key=lambda o: o.get("destroyed_time_s") or 0)
                   if o["team"] == moi["team"] and dedans(o.get("destroyed_time_s"))],
        "mid_boss_adverse": any(dedans(b.get("destroyed_time_s")) and b.get("team_claimed") != moi["team"]
                                for b in info.get("mid_boss") or []),
    }


def analyser(partie, compte, noms):
    info = partie.get("match_info") or partie
    joueurs = info["players"]
    moi = next((j for j in joueurs if j.get("account_id") == compte), None)
    if moi is None:
        raise Erreur("tu n'as pas joué cette partie")
    trajets = Trajets(info)
    lieux, duree = bases(joueurs, trajets), info.get("duration_s") or 0
    equipe = [j for j in joueurs if j["team"] == moi["team"]]
    lane = [j for j in joueurs if j["team"] != moi["team"] and moi.get("assigned_lane")
            and j.get("assigned_lane") == moi["assigned_lane"]] if duree >= BILAN_DE_LANE else []
    morts = {j["player_slot"]: morts_de(j, joueurs, trajets, lieux) for j in equipe}
    kills = max(1, sum(j.get("kills") or 0 for j in equipe))

    def mesurer(j):
        m = morts[j["player_slot"]]
        return {**{e: sum(e in x["erreurs"] for x in m) for e in MORTS}, "morts": len(m),
                "structures": releve(j, duree, "boss_damage"), "degats": releve(j, duree, "player_damage"),
                "participation": 100 * ((j.get("kills") or 0) + (j.get("assists") or 0)) / kills,
                "souls20": releve(j, 1200) if duree >= 1200 else None}
    a_moi, autres = mesurer(moi), [mesurer(j) for j in equipe if j is not moi]
    mesures = {k: [v, statistics.mean(x[k] for x in autres)] for k, v in a_moi.items()
               if v is not None and autres}
    for k, champ in zip(FACE_A_FACE, ("net_worth", "creep_kills", "deaths")):
        if lane:
            mesures[k] = [releve(moi, BILAN_DE_LANE, champ),
                          statistics.mean(releve(j, BILAN_DE_LANE, champ) for j in lane)]
    miennes = morts[moi["player_slot"]]
    victoire = moi["team"] == info.get("winning_team")
    coequipiers = [origine_des_souls(j) for j in equipe if j is not moi]
    miens = origine_des_souls(moi)
    return {
        "id": info["match_id"], "date": info.get("start_time") or 0, "duree": horodatage(duree),
        "heros": noms.get(moi["hero_id"], "?"), "victoire": victoire,
        "kda": [moi.get("kills") or 0, moi.get("deaths") or 0, moi.get("assists") or 0],
        # Street Brawl, bots, parties privées, annulées ou abandonnées : montrées, mais hors statistiques.
        "comptee": (info.get("game_mode", 1) == 1 and info.get("match_mode", 1) in (1, 4)
                    and not info.get("not_scored") and not moi.get("abandon_match_time_s")
                    and moi.get("player_match_outcome", 1) in (1, 2) and bool(trajets.trajets)),
        "sud": lieux[moi["team"]][1] < 0 if moi["team"] in lieux else None,
        "souls": {k: [n, statistics.mean(c[k] for c in coequipiers)] for k, n in miens.items()} if coequipiers else {},
        "courbe": [[s["time_stamp_s"], s.get("net_worth") or 0,
                    round(statistics.mean(releve(j, s["time_stamp_s"]) for j in equipe if j is not moi))]
                   for s in moi.get("stats") or []] if coequipiers else [],
        "avances": avances(info, moi),
        "degats_subis": degats_subis(info, moi["player_slot"], noms),
        "mesures": mesures, "tournant": None if victoire else tournant(info, moi, miennes),
        "morts": [{**m, "temps": horodatage(m["seconde"]),
                   "autour": [[noms.get(h, "?"), *reste] for h, *reste in m["autour"]],
                   "tueur": noms.get(m["tueur"], "?") if m["tueur"] is not None else "sbires ou structure"}
                  for m in miennes],
    }


def revue(mesures):
    """Ce qui a vraiment manqué dans une partie, du plus net au moins net : trois points au plus."""
    manques = []
    for k, (moi, reference) in mesures.items():
        if MESURES[k]:
            if moi < 0.75 * reference:
                manques.append((1 - moi / reference, k))
        elif k != "morts" and moi >= 2 and moi >= 1.5 * reference:  # une seule mort ne prouve rien
            manques.append((1 - reference / moi, k))
    return [k for _, k in sorted(manques, reverse=True)[:3]]


# ---------------------------------------------------------------- profil et objectif

def profil(bilans):
    """Compare le joueur à ses coéquipiers des mêmes parties : ça neutralise victoires et défaites."""
    lignes = {}
    for k, haut in MESURES.items():
        paires = [b["mesures"][k] for b in bilans if k in b["mesures"]]
        if len(paires) < 10:
            continue
        ecarts = [m - e for m, e in paires]
        erreur = statistics.stdev(ecarts) / math.sqrt(len(ecarts))
        z = statistics.mean(ecarts) / erreur * (1 if haut else -1) if erreur else 0
        lignes[k] = {"moi": statistics.mean(m for m, _ in paires),
                     "equipe": statistics.mean(e for _, e in paires), "z": round(z, 1),
                     "avis": "fort" if z >= 2 else "faible" if z <= -2 else "moyen"}
    return lignes


def nouvel_objectif(bilans, dernier=None):
    """Sur 5 parties : le point faible le plus net, sinon l'erreur la plus fréquente."""
    if len(bilans) < 3:
        return None
    recents = bilans[-30:]
    forces = profil(recents)
    choix = []
    for k in MORTS:
        habitude = 5 * statistics.mean(b["mesures"][k][0] for b in recents)
        if habitude >= 3:  # en dessous, il n'y a pas grand-chose à gagner
            choix.append((forces.get(k, {}).get("z", 0), -habitude, k,
                          {"cible": math.floor(habitude * 0.7), "habitude": round(habitude)}))
    reussites = 5 * statistics.mean(b["mesures"]["structures"][0] >= b["mesures"]["structures"][1]
                                    for b in recents)
    if reussites < 4 and forces.get("structures", {}).get("z", 0) <= -1:
        choix.append((forces["structures"]["z"], 0, "structures",
                      {"cible": min(5, math.floor(reussites) + 1), "habitude": round(reussites)}))
    # Un objectif réussi laisse sa place ; un objectif raté peut revenir.
    if dernier and dernier["reussi"] and len(choix) > 1:
        choix = [c for c in choix if c[2] != dernier["axe"]]
    if not choix:
        return None
    _, _, axe, valeurs = min(choix)
    return {"axe": axe, **valeurs, "depuis": bilans[-1]["date"]}


def suivre(bilans, objectif):
    cases = []
    for b in [b for b in bilans if b["date"] > objectif["depuis"]][:5]:
        moi, equipe = b["mesures"][objectif["axe"]]
        if objectif["axe"] == "structures":
            cases.append({"valeur": int(moi >= equipe), "ok": moi >= equipe})
        else:
            cases.append({"valeur": moi, "ok": moi <= objectif["cible"] / 5})
    total = sum(c["valeur"] for c in cases)
    reussi = total >= objectif["cible"] if objectif["axe"] == "structures" else total <= objectif["cible"]
    return {"cases": cases, "total": total, "fini": len(cases) == 5, "reussi": reussi}


def mettre_a_jour(bilans, actuel, dernier):
    """Renvoie (objectif en cours, dernier objectif terminé)."""
    if actuel:
        s = suivre(bilans, actuel)
        if not s["fini"]:
            return actuel, dernier
        dernier = {**actuel, "total": s["total"], "reussi": s["reussi"]}
    return nouvel_objectif(bilans, dernier), dernier
