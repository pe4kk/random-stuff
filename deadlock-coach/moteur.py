"""Relie ce qui s'est passé à ce que les vidéos enseignent. Ni réseau ni fichier : des faits en entrée,
des explications en sortie. Le direct et l'après-partie passent tous les deux par ici.

1. direct.py et analyse.py décrivent chaque mort par des FAITS.
2. points() en tire les erreurs mesurées.
3. choisir() trouve le conseil vidéo qui répond le mieux à ces faits.

Apprendre quelque chose de nouveau ne demande aucun code : une règle de notes/regles peut dire dans
« quand » à quels faits elle répond. Par exemple, seul chez eux après 8 minutes, tué par Ivy :

    "quand": [{"chez_eux": true, "allies": [0, 0], "minute": [8, null], "tueur": ["Ivy"]}]

Chaque accolade est un cas où TOUT doit être vrai ; il suffit qu'un cas de la liste corresponde.
Un nombre se compare à [minimum, maximum], null voulant dire « sans limite ».
"""
import math

import analyse

NOMBRE, OUI_NON, TEXTE = "nombre", "oui ou non", "texte"
FAITS = {  # tout ce qu'une règle peut demander. Un fait inconnu dans une partie ne correspond jamais.
    "minute": (NOMBRE, "minute de la mort"),
    "heros": (TEXTE, "ton héros"),
    "tueur": (TEXTE, "le héros qui t'a tué"),
    "allies": (NOMBRE, "alliés à moins de 35 m"),
    "ennemis": (NOMBRE, "ennemis à moins de 35 m, tueur compris"),
    "ecart": (NOMBRE, "ennemis de plus que ton groupe, toi compris"),
    "chez_eux": (OUI_NON, "du côté ennemi de la carte"),
    "lieu": (TEXTE, "lane, jungle, centre, base ou base ennemie"),
    "vie": (NOMBRE, "part de ta vie 15 secondes avant, en %"),
    "duree": (NOMBRE, "durée de cette vie, en secondes"),
    "revenu": (OUI_NON, "tu étais déjà mort dans cette partie"),
    "souls": (NOMBRE, "souls non dépensées"),
    "part_souls": (NOMBRE, "souls non dépensées, en % de ta richesse"),
    "ultime": (OUI_NON, "ton ultime était prêt depuis au moins 15 secondes"),
    "farm": (NOMBRE, "tes souls par minute pendant cette vie"),
    "farm_equipe": (NOMBRE, "celles de tes coéquipiers"),
    "part_farm": (NOMBRE, "ton farm en % de celui de tes coéquipiers"),
    "kills_equipe": (NOMBRE, "kills de ton équipe pendant cette vie"),
    "kills_moi": (NOMBRE, "ceux auxquels tu as participé"),
    "structures": (NOMBRE, "dégâts aux structures pendant cette vie"),
}
LANES = {"jaune": "lane jaune", "bleue": "lane bleue", "verte": "lane verte"}
POINTS = 3  # pas plus d'erreurs à la fois : au-delà, on n'en corrige aucune


def milliers(n):
    return f"{round(n):,}".replace(",", "\u202f")


def completer(faits):
    """Ajoute les faits qui se déduisent des autres."""
    f = {k: v for k, v in faits.items() if v is not None}
    if "seconde" in f:
        f["minute"] = f["seconde"] / 60
    if "allies" in f and "ennemis" in f:
        f["ecart"] = f["ennemis"] - f["allies"] - 1
    if f.get("valeur") and "souls" in f:
        f["part_souls"] = 100 * f["souls"] / f["valeur"]
    if f.get("farm_equipe") and "farm" in f:
        f["part_farm"] = 100 * f["farm"] / f["farm_equipe"]
    return f


# ---------------------------------------------------------------- où

def situer(carte, sud, terrain):
    """L'endroit de la carte : (genre, en toutes lettres). sud : ta base est en bas de la carte."""
    if not carte:
        return None, None
    x, y = carte
    if not 0.17 < y < 0.83:
        chez_moi = (y > 0.5) == sud
        return ("base", "dans ta base") if chez_moi else ("base ennemie", "dans la base ennemie")
    cote = "" if 0.44 < y < 0.56 else ", de ton côté" if (y > 0.5) == sud else ", côté ennemi"
    if math.dist(carte, (0.5, 0.5)) < 0.05:
        return "centre", "au centre de la carte"

    def ecart(ligne):  # distance à une ligne brisée
        proche = 9
        for (ax, ay), (bx, by) in zip(ligne, ligne[1:]):
            long2 = (bx - ax) ** 2 + (by - ay) ** 2
            t = min(1, max(0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / long2)) if long2 else 0
            proche = min(proche, math.dist((x, y), (ax + t * (bx - ax), ay + t * (by - ay))))
        return proche
    lanes = {nom: ecart(l) for nom, l in (terrain or {}).get("lanes", {}).items()}
    if lanes and lanes[nom := min(lanes, key=lanes.get)] < 0.045:  # 25 mètres
        return "lane", f"sur la {LANES.get(nom, 'lane')}{cote}"
    return "jungle", f"dans la jungle{cote}"


# ---------------------------------------------------------------- les erreurs mesurées

def points(faits):
    """Les erreurs de cette vie, de la plus grave à la moins grave : trois au plus."""
    f, trouves = completer(faits), []

    def dire(mesure, titre, texte):
        trouves.append({"titre": titre, "texte": texte, "mesure": mesure})
    allies, ennemis, seconde, duree = f.get("allies"), f.get("ennemis", 0), f.get("seconde", 0), f.get("duree", 0)
    if seconde >= analyse.FIN_DE_LANE and allies is not None:
        if allies == 0 and f.get("chez_eux") and ennemis:
            dire("isolee", f"Seul contre {ennemis} chez eux" if ennemis > 1 else "Seul en zone ennemie",
                 "Avant d'avancer, vérifie qu'un allié peut venir t'aider.")
        elif ennemis >= allies + (3 if allies else 2):
            dire("inferiorite", f"Vous étiez {allies + 1} contre {ennemis}" if allies else f"Seul contre {ennemis}",
                 "Quand le compte n'est pas bon, recule tout de suite.")
    if f.get("revenu") and duree < 90:
        dire("enchainee", f"Mort {5 * round(duree / 5)} s après ton retour", "Rejoins d'abord un allié avant de te battre.")
    if f.get("souls", 0) >= 1600 and f.get("part_souls", 0) >= 15:
        dire("souls20", f"{milliers(f['souls'])} souls non dépensées", "Achète avant de repartir te battre.")
    if duree > 15 and 0 < f.get("vie", 100) < 40:
        dire("morts", f"Déjà à {round(f['vie'])} % de vie", "C'était 15 s avant ta mort. Recule plus tôt.")
    if f.get("ultime"):
        dire("participation", "Ton ultime était prêt", "Tu ne l'as pas utilisé dans ce combat.")
    if duree >= 180:
        if f.get("part_farm", 100) < 70:
            dire("souls20" if seconde > analyse.BILAN_DE_LANE else "souls9",
                 f"{milliers(f['farm'])} souls par minute",
                 f"Tes coéquipiers : {milliers(f['farm_equipe'])}. Farme entre deux combats.")
        kills, avec_moi = f.get("kills_equipe", 0), f.get("kills_moi", 0)
        if kills >= 4 and avec_moi < 0.25 * kills:
            dire("participation", f"{kills} kills de ton équipe, {avec_moi} avec toi", "Rejoins les combats plus tôt.")
        if f.get("structures", 1) <= 0 and seconde >= 12 * 60 and duree >= 240:
            dire("structures", f"Aucune structure frappée en {round(duree / 60)} min",
                 "Après un combat gagné, tape un Walker ou un Guardian.")
    return trouves[:POINTS]


# ---------------------------------------------------------------- le conseil vidéo qui y répond

def verifier(quand):
    """Refuse une condition que le moteur ne comprendrait pas. Lève ValueError."""
    def nombre(v):
        return v is None or type(v) in (int, float)
    if not isinstance(quand, list) or not 1 <= len(quand) <= 10:
        raise ValueError("« quand » doit être une liste de 1 à 10 cas")
    for cas in quand:
        if not isinstance(cas, dict) or not cas:
            raise ValueError("chaque cas de « quand » doit contenir au moins un fait")
        for nom, attendu in cas.items():
            genre = FAITS.get(nom, (None,))[0]
            juste = {NOMBRE: isinstance(attendu, list) and len(attendu) == 2 and all(map(nombre, attendu))
                     and attendu != [None, None],
                     OUI_NON: isinstance(attendu, bool),
                     TEXTE: isinstance(attendu, list) and 1 <= len(attendu) <= 40
                     and all(isinstance(t, str) and t for t in attendu)}.get(genre)
            if not juste:
                raise ValueError(f"« quand » : {nom} est inconnu ou mal écrit")
    return quand


def correspond(cas, faits):
    for nom, attendu in cas.items():
        v = faits.get(nom)
        if v is None:
            return False
        genre = FAITS[nom][0]
        if genre == OUI_NON and v != attendu or genre == TEXTE and v not in attendu:
            return False
        if genre == NOMBRE and not (attendu[0] is None or v >= attendu[0]) & (attendu[1] is None or v <= attendu[1]):
            return False
    return True


def choisir(onglets, faits, erreurs, deja=()):
    """Le conseil le plus utile pour cette mort. deja : les titres déjà montrés, pour varier.

    Répondre à l'erreur principale passe toujours avant, puis vient décrire exactement la situation."""
    f, notes = completer(faits), []
    for o in onglets:
        if o["heros"] and o["titre"] != f.get("heros"):
            continue
        for n, r in enumerate(o["regles"]):
            justes = [len(cas) for cas in r.get("quand", []) if correspond(cas, f)]
            rangs = [i for i, p in enumerate(erreurs) if p["mesure"] in r.get("pour", [])]
            if o["nom"] == "lane" and f.get("minute", 0) > 12:
                continue  # un conseil de lane n'aide plus à 30 minutes
            if erreurs and 0 not in rangs and r.get("pour"):
                continue  # il corrige autre chose que la cause affichée en grand
            if not justes and (not rangs or r.get("quand")):  # « quand » écrit mais faux : ce n'est pas le sujet
                continue
            note = 10 * max(justes, default=0) + 4 * o["heros"] + sum((0, 8, 4)[i] for i in rangs)
            notes.append((0 not in rangs, 15 * deja.count(r["titre"]) - note, n, o["nom"], r["titre"]))
    if not notes:
        return None
    *_, onglet, titre = min(notes)
    return {"onglet": onglet, "titre": titre}
