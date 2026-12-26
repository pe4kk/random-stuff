"""La petite fenêtre affichée par-dessus le jeu. Lancée par direct.py, qui lui envoie son contenu en JSON.

C'est une fenêtre Windows ordinaire : rien n'est injecté dans le jeu. Les clics passent au travers et
elle ne prend jamais le clavier. Il faut jouer en « fenêtré sans bordure » pour la voir.
"""
import json
import sys
import tkinter as tk
from tkinter import font

FOND, CARTE, TEXTE, DOUX, OR, MAL = "#14181a", "#1d2325", "#ece7da", "#a3aba8", "#e3b25f", "#ef8a74"
LARGEUR = 400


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

    def police(taille, gras=False):
        return font.Font(family="Segoe UI", size=-round(taille * e), weight="bold" if gras else "normal")
    cadre = tk.Frame(racine, bg=FOND, highlightthickness=1, highlightbackground="#333c3e")
    cadre.pack(fill="both", expand=True)
    marge = round(16 * e)
    largeur = place = round(LARGEUR * e) - 2 * marge - 2
    tete = tk.Frame(cadre, bg=FOND)
    tete.pack(fill="x", padx=marge, pady=(marge, round(6 * e)))
    if contenu.get("image"):
        try:
            image = tk.PhotoImage(file=contenu["image"])
            image = image.subsample(max(1, round(image.width() / (56 * e))))
            place -= image.width() + round(12 * e)
            tete.image = image  # sinon Tk l'efface aussitôt
            tk.Label(tete, image=image, bg=FOND, bd=0).pack(side="left", padx=(0, round(12 * e)))
        except tk.TclError:
            pass  # sans portrait, le reste suffit

    def ligne(parent, texte, taille, couleur, gras=False, dessous=0, place=largeur):
        tk.Label(parent, text=texte, font=police(taille, gras), fg=couleur, bg=FOND, justify="left", anchor="w",
                 bd=0, padx=0, wraplength=place - 4).pack(fill="x", pady=(0, round(dessous * e)))
    titres = tk.Frame(tete, bg=FOND)
    titres.pack(side="left", fill="x", expand=True)
    ligne(titres, contenu["titre"], 18, TEXTE, True, place=place)
    if contenu.get("sous_titre"):
        ligne(titres, contenu["sous_titre"], 14, DOUX, place=place)
    corps = tk.Frame(cadre, bg=FOND)
    corps.pack(fill="x", padx=marge, pady=(round(4 * e), round(8 * e)))
    for p in contenu.get("points", []):
        ligne(corps, p["titre"], 16, MAL, True)
        ligne(corps, p["texte"], 15, TEXTE, dessous=8)
    if contenu.get("pied"):
        ligne(corps, contenu["pied"], 14, OR, dessous=4)
    racine.update_idletasks()
    haut, bord = racine.winfo_reqheight(), round(24 * e)
    x = bord if contenu.get("cote") == "gauche" else racine.winfo_screenwidth() - round(LARGEUR * e) - bord
    racine.geometry(f"{round(LARGEUR * e)}x{haut}+{x}+{round((ecran - haut) * 0.4)}")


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
