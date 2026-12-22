# grille.py sortie.png a.png b.png … : assemble des images, deux par ligne
import sys; from PIL import Image
I=[Image.open(p).convert("RGB").resize((960,540)) for p in sys.argv[2:]]; g=Image.new("RGB",(1920,540*((len(I)+1)//2)))
for i,a in enumerate(I): g.paste(a,(960*(i%2),540*(i//2)))
g.save(sys.argv[1])
