"""La partie en cours : explique chaque mort pendant que tu joues.

Rien ne touche au jeu. Son journal (option de lancement -condebug) donne le numéro de la partie, puis
les données viennent de la diffusion spectateur, publique et en retard d'environ 35 secondes.
Unlock n'en montre que ce qui t'est déjà arrivé : jamais où sont les ennemis.
"""
import json
import math
import re
import statistics
import subprocess
import sys
import threading
import time
import traceback
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from pathlib import Path

import analyse
import coach

API = "https://api.deadlock-api.com/v1"
STEAM64 = 76561197960265728
TICKS = 64                       # relevés du serveur par seconde
MASQUE = 0x3FFF                  # une référence d'entité contient son numéro et un compteur
DUREE_MAX = 2 * 3600
EQUIPES = (2, 3)                 # la base de l'équipe 2 est au sud, celle de l'équipe 3 au nord

# Une valeur par seconde. Un simple WHERE ferait attendre des minutes : le service enverrait par paquets.
SECONDE = "unnest(array_slice(make_array({0}), 1, CASE WHEN tick % 64 = 0 THEN 1 ELSE 0 END))"
GLOBAL = '"m_PlayerDataGlobal__{0}"'
REQUETES = {
    "debut": 'SELECT tick, "m_pGameRules__m_flGameStartTime" AS debut FROM CCitadelGameRulesProxy',
    "kills": "SELECT tick, entindex_victim AS victime, entindex_attacker AS tueur FROM HeroKilledEvent",
    "joueurs": 'SELECT tick, entity_index AS id, "m_steamID" AS steam, "m_iTeamNum" AS equipe, "m_hHeroPawn" AS pion, '
               + ", ".join(f"{GLOBAL.format(c)} AS {nom}" for c, nom in (
                   ("m_nHeroID", "heros"), ("m_iGoldNetWorth", "valeur"), ("m_iObjectiveDamage", "structures"),
                   ("m_iPlayerKills", "kills"), ("m_iPlayerAssists", "assists"), ("m_bAlive", "vivant"),
                   ("m_bUltimateTrained", "ultime"), ("m_flUltimateCooldownEnd", "ultime_fin")))
               + f", {SECONDE.format(GLOBAL.format('m_iGold'))} AS souls FROM CCitadelPlayerController",
    "pions": 'SELECT tick, entity_index AS id, "m_iMaxHealth" AS vie_max, "m_flDeathTime" AS mort, '
             + ", ".join(f'"CBodyComponent__{c}" AS {nom}' for c, nom in (
                 ("m_cellX", "cx"), ("m_cellY", "cy"), ("m_vecX", "x"), ("m_vecY", "y")))
             + f', {SECONDE.format(chr(34) + "m_iHealth" + chr(34))} AS vie FROM CCitadelPlayerPawn',
}


# ---------------------------------------------------------------- journal du jeu

LOBBY = re.compile(rb"Lobby\s+\d+\s+for\s+Match\s+(\d+)\s+(created|destroyed)", re.I)


def trouver_journal(steam):
    """Le journal du jeu, ou None. Le jeu peut être installé sur un autre disque que Steam."""
    if not steam:
        return None
    dossiers = [Path(steam)]
    try:
        texte = (Path(steam) / "steamapps" / "libraryfolders.vdf").read_text(encoding="utf-8", errors="replace")
        dossiers += [Path(d.replace("\\\\", "\\")) for d in re.findall(r'"path"\s+"([^"]+)"', texte)]
    except OSError:
        pass
    for d in dossiers:
        jeu = d / "steamapps" / "common" / "Deadlock" / "game" / "citadel"
        if jeu.is_dir():
            return jeu / "console.log"
    return None


class Journal:
    """Suit la fin du fichier et retient la partie en cours."""
    def __init__(self, chemin):
        self.chemin, self.lu, self.reste, self.partie = Path(chemin), None, b"", None

    def lire(self):
        try:
            infos = self.chemin.stat()
            if self.lu is None:  # Unlock démarre après le jeu : la partie a peut-être déjà commencé
                self.lu = max(0, infos.st_size - 5_000_000) if time.time() - infos.st_mtime < 300 else infos.st_size
            elif infos.st_size < self.lu:  # le jeu a recommencé son journal
                self.lu, self.reste, self.partie = 0, b"", None
            with self.chemin.open("rb") as f:
                f.seek(self.lu)
                nouveau = f.read()
        except OSError:
            return self.partie
        self.lu += len(nouveau)
        *lignes, self.reste = (self.reste + nouveau).split(b"\n")
        for m in filter(None, map(LOBBY.search, lignes)):
            numero, etat = int(m[1]), m[2].lower()
            if etat == b"created" and numero:
                self.partie = numero
            elif numero == self.partie:
                self.partie = None
        return self.partie


# ---------------------------------------------------------------- ce qui se passe dans la partie

def milliers(n):
    return f"{round(n):,}".replace(",", "\u202f")


class Suivi:
    """Reçoit les données de la partie et explique les morts d'un joueur. Aucun réseau ici."""
    def __init__(self, compte):
        self.steam, self.debut = compte + STEAM64, 0
        self.joueurs = {}                 # numéro du joueur : sa dernière ligne
        self.passe = defaultdict(list)    # numéro du joueur : toutes ses lignes
        self.lieux = defaultdict(list)    # numéro du pion : (tick, x, y, part de vie)
        self.heures = {}                  # numéro du pion : heure de sa dernière mort, pour le serveur
        self.kills = {}                   # (tick, victime) : tueur
        self.vus = defaultdict(int)       # dernier tick reçu par source
        self.numero, self.en_attente = 0, []
        self.derniere = None              # tick de la mort précédente

    @property
    def moi(self):
        return next((j for j in self.joueurs.values() if j["steam"] == self.steam), None)

    def recevoir(self, source, l):
        tick = l["tick"]
        if source == "debut":
            self.debut = l["debut"] or self.debut
        elif source == "kills":
            self.kills[tick, l["victime"]] = l["tueur"]
        elif source == "pions":
            passe = self.lieux[l["id"]]
            if tick >= self.vus["pions"]:
                self.heures[l["id"]] = l["mort"]
            if l["vie"] is not None and l["cx"] is not None and (not passe or tick > passe[-1][0]):
                passe.append((tick, l["cx"] * 512 + l["x"] - 32768, l["cy"] * 512 + l["y"] - 32768,
                              l["vie"] / l["vie_max"] if l["vie_max"] else 0))
                del passe[:-120]          # deux minutes suffisent
        elif source == "joueurs":
            passe = self.passe[l["id"]]
            if l["equipe"] not in EQUIPES or not l["pion"] or (passe and tick <= passe[-1]["tick"]):
                return                    # spectateur, ou données déjà reçues avant une coupure
            avant = passe[-1] if passe else None
            passe.append(l)
            self.joueurs[l["id"]] = l
            if l["steam"] == self.steam and avant and avant["vivant"] and not l["vivant"]:
                self.en_attente.append(tick)
        self.vus[source] = max(self.vus[source], tick)

    def nouvelles_morts(self, tout=False):
        """Les morts dont toutes les données sont arrivées. Au bout de 10 s, on fait sans le reste.
        Un relevé n'est complet qu'au début du suivant : les joueurs arrivent un par un."""
        pretes = [t for t in self.en_attente if tout or self.vus["joueurs"] >= t + 10 * TICKS
                  or (min(self.vus["joueurs"], self.vus["pions"]) > t and self._mort_exacte(t))]
        self.en_attente = [t for t in self.en_attente if t not in pretes]
        # Sans annonce de mort, c'est une renaissance (Rejuvenator) ou la fin de la partie.
        return [self.expliquer(*m) for m in map(self._mort_exacte, pretes) if m]

    def _mort_exacte(self, tick):
        """Le relevé tombe jusqu'à une seconde après la mort."""
        pion = self.moi["pion"] & MASQUE
        return next(((t, tueur) for (t, victime), tueur in self.kills.items()
                     if victime == pion and tick - 3 * TICKS <= t <= tick), None)

    def _ou(self, joueur, tick):
        """(x, y, vie) au dernier relevé avant cet instant."""
        proches = [p for p in self.lieux[joueur["pion"] & MASQUE] if tick - 4 * TICKS <= p[0] < tick]
        return proches[-1][1:] if proches else None

    def expliquer(self, tick, tueur):
        moi = self.moi
        # L'heure du serveur ignore les pauses. Moins celle du début, c'est l'horloge affichée dans le jeu.
        heure = self.heures.get(moi["pion"] & MASQUE) or tick / TICKS + self.debut
        seconde = max(0, heure - self.debut)
        # La vie qui vient de finir : depuis le retour en jeu, ou depuis le début du suivi.
        passe = [l for l in self.passe[moi["id"]] if l["tick"] < tick] or [moi]
        revenu, self.derniere = self.derniere, tick
        if revenu is not None:
            passe = [l for l in passe if l["tick"] > revenu + TICKS and l["vivant"]] or passe[-1:]
        depart, fin = passe[0], passe[-1]
        duree = (tick - depart["tick"]) / TICKS
        ici = self._ou(moi, tick)
        auteur = next((j for j in self.joueurs.values() if tueur is not None and j["pion"] & MASQUE == tueur), None)
        allies = ennemis = None
        avance = False
        if ici:
            allies = ennemis = 0
            for j in self.joueurs.values():
                p = self._ou(j, tick)
                if j is moi or not p or not p[2]:
                    continue
                proche = math.dist(ici[:2], p[:2]) <= analyse.RAYON * analyse.UNITES_PAR_METRE
                if j["equipe"] == moi["equipe"]:
                    allies += proche
                else:
                    ennemis += proche or j is auteur
            avance = ici[1] * (1 if moi["equipe"] == EQUIPES[0] else -1) > 0
        gains = {k: fin[k] - depart[k] for k in ("valeur", "structures", "kills", "assists")}
        self.numero += 1
        return {
            "numero": self.numero, "temps": coach.horodatage(int(seconde)),
            "heros": moi["heros"], "tueur": auteur["heros"] if auteur else None, "allies": allies, "ennemis": ennemis,
            "carte": analyse.sur_carte(*ici[:2]) if ici else None,
            "duree": round(duree), "gains": gains,
            "points": self._points(tick, heure, depart, fin, duree, gains, allies, ennemis, avance,
                                   revenu is not None),
        }

    def _points(self, tick, heure, depart, fin, duree, gains, allies, ennemis, avance, revenu):
        """Les erreurs de cette vie, de la plus grave à la moins grave : trois au plus."""
        points, seconde = [], heure - self.debut

        def dire(titre, texte, mesure):
            points.append({"titre": titre, "texte": texte, "mesure": mesure})
        if seconde >= analyse.FIN_DE_LANE and allies is not None:
            if allies == 0 and avance and ennemis:
                dire(f"Seul contre {ennemis} chez eux" if ennemis > 1 else "Seul en zone ennemie",
                     "Avant d'avancer, vérifie qu'un allié peut venir t'aider.", "isolee")
            elif ennemis >= allies + (3 if allies else 2):
                dire(f"Vous étiez {allies + 1} contre {ennemis}" if allies else f"Seul contre {ennemis}",
                     "Quand le compte n'est pas bon, recule tout de suite.", "inferiorite")
        if revenu and duree < 90:
            dire(f"Mort {round(duree)} s après ton retour", "Rejoins d'abord un allié avant de te battre.", "enchainee")
        if fin["souls"] >= 1600 and fin["souls"] >= 0.15 * fin["valeur"]:
            dire(f"{milliers(fin['souls'])} souls non dépensées", "Achète avant de repartir te battre.", "souls20")
        avant = [p for p in self.lieux[fin["pion"] & MASQUE] if p[0] <= tick - 15 * TICKS]
        if avant and duree > 15 and 0 < avant[-1][3] < 0.4:
            dire(f"Déjà à {round(100 * avant[-1][3])} % de vie", "C'était 15 s avant ta mort. Recule plus tôt.", "morts")
        if fin["ultime"] and (fin["ultime_fin"] or 0) < heure - 15:
            dire("Ton ultime était prêt", "Tu ne l'as pas utilisé dans ce combat.", "participation")
        if duree >= 180:
            equipe = [p for j in self.joueurs.values() if j["equipe"] == fin["equipe"] and j["id"] != fin["id"]
                      if (p := [l for l in self.passe[j["id"]] if depart["tick"] <= l["tick"] < tick])]
            leurs = statistics.mean([p[-1]["valeur"] - p[0]["valeur"] for p in equipe] or [0])
            if gains["valeur"] < 0.7 * leurs:
                dire(f"{milliers(gains['valeur'] * 60 / duree)} souls par minute",
                     f"Tes coéquipiers : {milliers(leurs * 60 / duree)}. Farme entre deux combats.",
                     "souls20" if seconde > analyse.BILAN_DE_LANE else "souls9")
            kills = gains["kills"] + sum(p[-1]["kills"] - p[0]["kills"] for p in equipe)
            if kills >= 4 and gains["kills"] + gains["assists"] < 0.25 * kills:
                dire(f"{kills} kills de ton équipe, {gains['kills'] + gains['assists']} avec toi",
                     "Rejoins les combats plus tôt.", "participation")
            if gains["structures"] <= 0 and seconde >= 12 * 60 and duree >= 240:
                dire(f"Aucune structure frappée en {round(duree / 60)} min",
                     "Après un combat gagné, tape un Walker ou un Guardian.", "structures")
        return points[:3]


# ---------------------------------------------------------------- diffusion

class Diffusion:
    """Lit la partie en direct, une connexion par source, et se reconnecte après une coupure."""
    def __init__(self, partie, suivi):
        self.partie, self.suivi = partie, suivi
        self.fin, self.verrou, self.recu = threading.Event(), threading.Lock(), 0
        self.debut = time.time()
        for source in REQUETES:
            threading.Thread(target=self._suivre, args=(source,), daemon=True).start()

    def _suivre(self, source):
        echecs = 0
        while not self.fin.is_set() and time.time() - self.debut < DUREE_MAX:
            avant = self.recu
            try:
                self._lire(source)
            except (OSError, ValueError, KeyError) as e:
                print(f"Direct {source} : {type(e).__name__} {e}")
            echecs = 0 if self.recu > avant else echecs + 1
            if echecs >= 10:  # partie finie, ou jamais diffusée
                self.fin.set()
            self.fin.wait(15)  # le service accepte 20 demandes par minute

    def _lire(self, source):
        url = f"{API}/matches/demo/live/query?" + urllib.parse.urlencode(
            {"match_id": self.partie, "query": REQUETES[source]})
        requete = urllib.request.Request(url, headers={"User-Agent": "deadlock-coach/2.0"})
        with urllib.request.urlopen(requete, timeout=60) as r:
            for ligne in r:
                if self.fin.is_set():
                    return
                if not ligne.startswith(b"data:"):
                    continue
                donnees = json.loads(ligne[5:])
                if "tick" in donnees:
                    with self.verrou:
                        self.recu += 1
                        self.suivi.recevoir(source, donnees)
                elif "error" in donnees:
                    print(f"Direct {source} : {str(donnees['error'])[:200]}")


# ---------------------------------------------------------------- chef d'orchestre

AIDE = ("Pour les explications en pleine partie : dans Steam, clic droit sur Deadlock, Propriétés, "
        "puis écris -condebug dans « Options de lancement ».")


class Direct:
    """Surveille le journal, suit la partie et prévient à chaque mort."""
    def __init__(self, reglages, steam, compte, prevenir):
        """steam() et compte() renvoient None tant que Steam n'est pas ouvert.
        prevenir(mort) affiche une mort, prevenir(None) confirme que la partie est suivie."""
        self.reglages, self.steam, self.compte, self.prevenir = reglages, steam, compte, prevenir
        self.journal = self.diffusion = None
        self.confirmee = None
        self.etat = {"message": "", "partie": None, "morts": []}

    def tourner(self):
        while True:
            try:
                self.tour()
            except Exception:  # quoi qu'il arrive, le suivi continue
                traceback.print_exc(file=sys.stdout)
            time.sleep(1)

    def tour(self):
        if not self.journal:
            chemin = self.reglages.get("journal") or trouver_journal(self.steam())
            if not chemin:
                return
            self.journal = Journal(chemin)
        partie = self.journal.lire()
        d = self.diffusion
        if d and d.partie != partie:
            d.fin.set()
            self._annoncer(d, tout=True)
            self.diffusion = d = None
        if partie and not d and self.compte():
            self.diffusion = d = Diffusion(partie, Suivi(self.compte()))
            self.etat = {"message": "Partie trouvée", "partie": partie, "morts": []}
            print(f"Partie {partie} suivie en direct")
        if d:
            if d.recu and self.confirmee != partie:
                self.confirmee = partie
                self.prevenir(None)
            self._annoncer(d)
        self.etat = {**self.etat, "message":
                     ("Partie terminée ou non diffusée" if d.fin.is_set() else "Partie suivie en direct" if d.recu
                      else "Partie trouvée, connexion au direct") if d
                     else "" if self.journal.chemin.exists() else AIDE}

    def _annoncer(self, d, tout=False):
        with d.verrou:
            morts = d.suivi.nouvelles_morts(tout)
        for mort in morts:
            self.etat = {**self.etat, "morts": [*self.etat["morts"], self.prevenir(mort) or mort]}


def montrer(contenu):
    """Affiche la pop-up dans un autre programme : si elle échoue, Unlock continue."""
    p = subprocess.Popen([sys.executable, str(coach.ICI / "popup.py")], stdin=subprocess.PIPE,
                         creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    p.stdin.write(json.dumps(contenu).encode())
    p.stdin.close()
    return p
