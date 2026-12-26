"""Regarde les vidéos depuis une session Claude dans le cloud, sans le PC du joueur.

    python3 nuage.py               regarde ce que le quota du jour permet, pendant 9 minutes au plus
    python3 nuage.py --minutes 30  pareil, plus longtemps

Tout ce qui doit durer est dans notes/, car la machine est effacée après chaque session :
  etat.json          les vidéos connues et le temps déjà utilisé
  videos/<id>.json   une vidéo et ses fiches
  regles/            les règles, rédigées ensuite par Claude à partir des fiches
La vraie clé Gemini est ajoutée en route par le proxy : ce programme ne la voit jamais.
"""
import argparse
import json
import os
import signal
import sqlite3
import sys
import time
from contextlib import closing

import coach

NOTES = coach.ICI / "notes"


class Gemini(coach.Gemini):
    """Retient pourquoi Gemini a cessé de répondre, pour le résumé final."""
    panne = None

    def json(self, parties, schema):
        self.panne = None
        try:
            return super().json(parties, schema)
        except coach.Indisponible as e:
            self.panne = str(e)
            raise


# ---------------------------------------------------------------- fichiers <-> base

def lisible(valeur):
    """Une liste rangée en texte dans la base devient une vraie liste, plus facile à relire."""
    if isinstance(valeur, str) and valeur.startswith("["):
        try:
            liste = json.loads(valeur)
        except ValueError:
            return valeur
        if en_texte(liste) == valeur:  # seulement si le retour en base est exact
            return liste
    return valeur


def en_texte(valeur):
    return json.dumps(valeur, ensure_ascii=False) if isinstance(valeur, list) else valeur


def lignes(base, requete, *valeurs):
    return [{k: lisible(l[k]) for k in l.keys()} for l in base.execute(requete, valeurs)]


def inserer(base, table, ligne):
    """Ignore les colonnes que la base ne connaît pas ; celles qui manquent gardent leur défaut."""
    connues = {c["name"] for c in base.execute(f"PRAGMA table_info({table})")}
    ligne = {k: en_texte(v) for k, v in ligne.items() if k in connues}
    base.execute(f"INSERT OR REPLACE INTO {table}({','.join(ligne)}) VALUES({','.join('?' * len(ligne))})",
                 list(ligne.values()))


def reconstruire(notes):
    """Base en mémoire, refaite depuis les fichiers."""
    etat, *videos = [json.loads(f.read_text(encoding="utf-8")) if f.exists() else {} for f in
                     (notes / "etat.json", *sorted((notes / "videos").glob("*.json")))]
    base = coach.ouvrir_base(":memory:")
    for table in ("consommation", "videos"):
        for ligne in etat.get(table, []):
            inserer(base, table, ligne)
    for d in videos:
        # Fichier écrit avant etat.json : en cas d'arrêt entre les deux, c'est lui qui est à jour.
        inserer(base, "videos", d["video"])
        for fiche in d["fiches"]:
            inserer(base, "fiches", {**fiche, "video": d["video"]["id"]})
    base.commit()
    return base


def ecrire(chemin, contenu):
    """Remplace le fichier d'un seul coup, et seulement s'il change."""
    texte = json.dumps(contenu, ensure_ascii=False, indent=1) + "\n"
    if chemin.exists() and chemin.read_text(encoding="utf-8") == texte:
        return
    chemin.parent.mkdir(parents=True, exist_ok=True)
    provisoire = chemin.with_name(chemin.name + ".tmp")
    provisoire.write_text(texte, encoding="utf-8")
    os.replace(provisoire, chemin)


def sauver(base, notes):
    videos = lignes(base, "SELECT * FROM videos ORDER BY id")
    for v in videos:
        fiches = [{k: x for k, x in f.items() if k not in ("id", "video")} for f in
                  lignes(base, "SELECT * FROM fiches WHERE video=? ORDER BY seconde, id", v["id"])]
        if fiches or v["statut"] == "vue":
            ecrire(notes / "videos" / f"{v['id']}.json", {"video": v, "fiches": fiches})
    ecrire(notes / "etat.json", {
        "consommation": lignes(base, "SELECT * FROM consommation ORDER BY jour"), "videos": videos})


# ---------------------------------------------------------------- passage du jour

def compter(base):
    return dict(base.execute("SELECT video, count(*) FROM fiches GROUP BY video").fetchall())


def raison_de_l_arret(base, gemini, config, jusqua):
    if not base.execute("SELECT 1 FROM videos WHERE statut='a_voir'").fetchone():
        return "plus de vidéo à regarder"
    if gemini.panne:
        return ("quota Gemini atteint" if "429" in gemini.panne else "Gemini indisponible") + f" ({gemini.panne})"
    if time.time() > jusqua:
        return "durée maximale atteinte, relance la commande pour continuer"
    limites = config["limites"]
    if coach.consomme(base) + (limites["minutes_par_morceau"] + 2) * 60 > limites["minutes_par_jour"] * 60:
        return "minutes du jour utilisées"
    return "vidéos restantes en échec, à réessayer au prochain passage"


def passage(notes, config, minutes):
    jusqua = time.time() + minutes * 60
    with closing(reconstruire(notes)) as base:  # un fichier abîmé arrête tout ici, avant d'écrire quoi que ce soit
        regarder(base, notes, config, jusqua)


def regarder(base, notes, config, jusqua):
    # Un appel bloqué ne doit pas user toute la durée permise.
    gemini = Gemini("ajoutee-par-le-proxy", config["ia"]["modeles"], attente=5, delai=280)
    avant, vues = compter(base), 0
    try:
        vues = coach.nourrir(base, gemini, config, {}, notes / "regles", regles=False, jusqua=jusqua,
                             apres=lambda: sauver(base, notes))
        raison = raison_de_l_arret(base, gemini, config, jusqua)
    except coach.CleRefusee as e:
        raison = f"clé Gemini absente ou refusée ({e})"
    except coach.Indisponible as e:
        raison = str(e)
    except OSError as e:
        if "403" not in str(e):
            raise
        raison = f"clé Gemini absente : le proxy bloque encore l'accès ({e})"
    finally:
        sauver(base, notes)
    nouvelles = {v: n - avant.get(v, 0) for v, n in compter(base).items() if n > avant.get(v, 0)}
    restantes = base.execute("SELECT count(*) FROM videos WHERE statut='a_voir'").fetchone()[0]
    print(f"\nVidéos terminées : {vues} (encore {restantes} à voir)")
    print(f"Nouvelles notes : {sum(nouvelles.values())}")
    for v, n in sorted(nouvelles.items()):
        print(f"  {notes / 'videos' / v}.json : {n}")
    print(f"Arrêt : {raison}")


def principal(args):
    options = argparse.ArgumentParser(description="Regarde des vidéos et range les notes dans notes/.")
    options.add_argument("--minutes", type=float, default=9, help="aucun nouveau morceau après cette durée")
    minutes = options.parse_args(args).minutes
    try:
        passage(NOTES, coach.lire_toml(coach.ICI / "config.toml"), minutes)
        return 0
    except (coach.Erreur, OSError, ValueError, KeyError, sqlite3.Error) as e:
        print(f"Erreur : {type(e).__name__} {e}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    coach.sorties_utf8()
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(143))  # arrêté de force : on sauve quand même
    sys.exit(principal(sys.argv[1:]))
