"""La petite fenêtre affichée par-dessus le jeu. Lancée par direct.py, qui lui envoie son contenu en JSON.

C'est une fenêtre Windows ordinaire : rien n'est injecté dans le jeu. Les clics passent au travers et
elle ne prend jamais le clavier. Il faut jouer en « fenêtré sans bordure » pour la voir.
"""
import json
import math
import sys
import tkinter as tk
from tkinter import font

FOND, TEXTE, DOUX, OR, MAL, ALLIE = "#0f1618", "#f0eadc", "#aab5b2", "#e8b64c", "#f08573", "#5aa9e6"
LARGEUR = 430


def laisser_jouer(fenetre):
    """Windows : la fenêtre ignore la souris et ne peut pas devenir active."""
    if sys.platform != "win32":
        return
    import ctypes
    u = ctypes.windll.user32
    u.GetAncestor.restype = ctypes.c_void_p
    lire, ecrire = u.GetWindowLongPtrW, u.SetWindowLongPtrW
    lire.restype, lire.argtypes = ctypes.c_ssize_t, [ctypes.c_void_p, ctypes.c_int]
    ecrire.restype, ecrire.argtypes = ctypes.c_ssize_t, [ctypes.c_void_p, ctypes.c_int, ctypes.c_ssize_t]
    f = u.GetAncestor(ctypes.c_void_p(fenetre.winfo_id()), 2)
    # WS_EX_LAYERED, WS_EX_TRANSPARENT, WS_EX_NOACTIVATE, WS_EX_TOOLWINDOW
    ecrire(f, -20, lire(f, -20) | 0x80000 | 0x20 | 0x8000000 | 0x80)


def construire(racine, contenu):
    ecran = racine.winfo_screenheight()
    e = max(1, ecran / 1080)  # même taille apparente en 1440p et en 4K

    def u(n):
        return round(n * e)

    def ligne(parent, texte, taille, couleur, place, gras=False, dessous=0, mini=None):
        """mini : rétrécit jusqu'à cette taille pour tenir sur une seule ligne."""
        police = font.Font(family="Segoe UI", size=-u(taille), weight="bold" if gras else "normal")
        while mini and taille > mini and police.measure(texte) > place:
            taille -= 1
            police.configure(size=-u(taille))
        tk.Label(parent, text=texte, font=police, fg=couleur, bg=FOND, justify="left", anchor="w",
                 bd=0, padx=0, wraplength=place).pack(fill="x", pady=(0, u(dessous)))

    def bloc(parent, **place):
        f = tk.Frame(parent, bg=FOND)
        f.pack(**place)
        return f
    tk.Frame(racine, bg=OR, height=u(4)).pack(fill="x")
    cadre = bloc(racine, fill="both", expand=True, padx=u(18), pady=(u(12), u(14)))
    largeur, cote = u(LARGEUR) - 2 * u(18), u(132)

    tete = bloc(cadre, fill="x", pady=(0, u(8)))
    images = tete.images = []  # sinon Tk les efface aussitôt

    def visage(fichier, taille, bord, parent=tete, **place):
        try:
            image = tk.PhotoImage(file=fichier)
        except (TypeError, tk.TclError):
            return  # sans portrait, le reste suffit
        images.append(image.subsample(max(1, round(image.width() / u(taille)))))
        tk.Label(parent, image=images[-1], bg="#4a6067", bd=0, highlightthickness=u(2),
                 highlightbackground=bord).pack(**place)
    visage(contenu.get("image"), 44, MAL, side="left", padx=(0, u(12)))
    noms = bloc(tete, side="left", fill="x", expand=True)
    ligne(noms, contenu["titre"], 16, TEXTE, largeur - u(60), True)
    if contenu.get("sous_titre"):
        ligne(noms, contenu["sous_titre"], 16, DOUX, largeur - u(60))

    points = contenu.get("points", [])
    if points:  # une seule erreur en grand : en pleine partie, on ne lit que ça
        milieu = bloc(cadre, fill="x", pady=(0, u(6)))
        plan = mini_carte(milieu, contenu, cote)
        if plan:
            plan.pack(side="right", padx=(u(14), 0))
        texte = bloc(milieu, side="left", fill="x", expand=True, anchor="n")
        place = largeur - (cote + u(18) if plan else 0)
        ligne(texte, points[0]["titre"], 26, MAL, place, True, 4, mini=18)
        ligne(texte, points[0]["texte"], 16, TEXTE, place)
        eux = [f for f, allie in contenu.get("autour", []) if not allie][:4]
        if eux:
            groupe = bloc(texte, fill="x", pady=(u(8), 0))
            ligne(bloc(groupe, side="left", padx=(0, u(8))), f"Avec {contenu['titre'].partition('tué par ')[2] or 'lui'} :", 16, DOUX, place)
            for fichier in eux:
                visage(fichier, 30, MAL, groupe, side="left", padx=(0, u(5)))
        for p in points[1:2]:  # un seul rappel : on ne lit pas plus en pleine partie
            ligne(cadre, f"{p['titre'].partition(' souls')[0]} souls en poche : achète" if "souls non dépensées" in p["titre"] else f"Aussi : {p['titre'][0].lower()}{p['titre'][1:]}", 16, TEXTE, largeur, "souls non dépensées" in p["titre"], 4)
    if contenu.get("pied"):
        ligne(cadre, f"À lire après : {contenu['pied']}", 16, OR, largeur)
    racine.update_idletasks()
    haut, bord = racine.winfo_reqheight(), u(24)
    x = bord if contenu.get("cote") == "gauche" else racine.winfo_screenwidth() - u(LARGEUR) - bord
    racine.geometry(f"{u(LARGEUR)}x{haut}+{x}+{round((ecran - haut) * 0.4)}")


def mini_carte(parent, contenu, cote):
    """L'endroit de la mort sur la carte du jeu, en entier. Ta base est toujours en bas."""
    try:
        x, y = contenu["carte"]
        carte = tk.PhotoImage(file=contenu["fond"])
    except (KeyError, TypeError, ValueError, tk.TclError):
        return None
    n = max(1, math.ceil(carte.width() / cote))
    if contenu.get("sud") is False:
        x, y, n = 1 - x, 1 - y, -n  # un pas négatif retourne l'image
    carte = carte.subsample(n)
    c, l = tk.Canvas(parent, width=cote, height=cote, bg="#343f43", bd=0, highlightthickness=0), carte.width()
    bord = (cote - l) / 2
    c.image = carte
    c.create_image(cote / 2, cote / 2, image=carte)
    x, y, r = bord + x * l, bord + y * l, cote / 16
    c.create_text(cote / 2, cote - 2, text="Ta base", fill=TEXTE, font=("Segoe UI", -round(cote / 11)), anchor="s")
    c.create_oval(x - 2 * r, y - 2 * r, x + 2 * r, y + 2 * r, outline=MAL, width=2)
    c.create_oval(x - r, y - r, x + r, y + r, fill=MAL, outline=FOND, width=2)
    return c


def afficher(contenu):
    if sys.platform == "win32":
        import ctypes
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)  # sinon le texte est flou
        except (AttributeError, OSError):
            pass
    racine = tk.Tk()
    racine.withdraw()                 # invisible tant que les réglages ne sont pas faits
    racine.overrideredirect(True)     # sans bordure ; Tk n'active pas ce type de fenêtre
    racine.configure(bg=FOND)
    racine.attributes("-topmost", True)
    racine.attributes("-alpha", 0.94)
    construire(racine, contenu)
    laisser_jouer(racine)
    racine.deiconify()
    laisser_jouer(racine)             # Tk peut recréer la fenêtre en l'affichant
    racine.after(int(1000 * contenu.get("duree", 14)), racine.destroy)
    racine.mainloop()


if __name__ == "__main__":
    afficher(json.loads(sys.stdin.buffer.read()))
