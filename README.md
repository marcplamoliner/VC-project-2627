# Projecte de Visió per Computador: lectura de tiquets

El projecte té dues parts:

- **Part obligatòria (aquesta carpeta):** treu el fons de la foto, alinea i retalla el tiquet, separa el text del paper i posa cada bloc de text dins d'una caixa.
- **Part opcional ([`extensio/`](extensio/README.md)):** inclou un preprocessament avançat (Hough, homografia i línies per watershed), l'OCR, l'extracció del local, els articles i el total, i un classificador de línies.

```
foto → treure el fons → alinear i retallar → top-hat + Otsu → una caixa per bloc de text
```

## Fitxers

| Fitxer | Què fa |
|---|---|
| `pipeline.m` | Script principal. Processa el tiquet que s'indica a dalt de tot i en mostra el resultat. |
| `preprocessa.m` | Treu el fons, alinea i retalla el tiquet (versió del 19/11). |
| `binaritza.m` | Separa el text del paper amb un top-hat i Otsu. |
| `enquadra_text.m` | Posa cada bloc de text dins d'una caixa. |

Cal MATLAB amb la **Image Processing Toolbox**.

## Com s'executa

A `pipeline.m`, escriu el número del tiquet que vols mirar (de 1000 a 1199) i executa el fitxer:

```matlab
numTiquet = 1000;
```

El script llegeix `Dataset/<número>-receipt.jpg`, el preprocessa, el binaritza i n'enquadra el text. Després mostra en una figura l'original, la binarització i el tiquet alineat, amb una caixa vermella per a cada bloc de text.

## 1. Preprocessament (`preprocessa.m`)

1. Reduïm la imatge fins que el costat llarg fa 800 píxels.
2. Calculem la blancor V·(1−S) en HSV (P2). El paper és clar i poc saturat, i per això té una blancor alta.
3. Apliquem un filtre de mediana (P4) i un llindar d'Otsu (P11).
4. Fem neteja morfològica (P8): un tancament per tapar les lletres, `imfill` per omplir l'interior del paper i una obertura per tallar les unions primes amb el fons.
5. Ens quedem la regió més gran amb `bwlabel` i `regionprops` (P8).
6. Si el paper omple tota la foto, no retallem ni girem.
7. Passem a gris, pintem el fons de blanc i apliquem una altra mediana.
8. Girem segons l'eix llarg de la màscara (`regionprops`, `Orientation`), amb `imrotate` (P3), i retallem la caixa contenidora.

## 2. Binarització (`binaritza.m`)

Fem servir el top-hat i Otsu, com amb els grans d'arròs de la P11. Com que el text és fosc sobre paper clar, apliquem un tancament: aquest tancament elimina les lletres i deixa el fons amb les ombres. Restant el tiquet a aquest fons, queda només el text. Després estirem el contrast (P3) i apliquem Otsu.

## 3. Enquadre del text (`enquadra_text.m`)

1. Amb `bwareaopen` treiem el soroll. Amb `bwlabel` i `regionprops` mesurem l'alçada típica de les lletres (P11).
2. Treiem les taques massa altes, com ombres, vores o logotips.
3. Fem un tancament amb un rectangle horitzontal d'1,5 vegades l'alçada de lletra (P9). Així s'uneixen les lletres d'una paraula i les paraules properes, però la descripció i el preu queden en blocs separats.
4. Calculem la `BoundingBox` de cada bloc (P11) i descartem els blocs que no tenen alçada de text.

## Casos que fallen

- **Gir erroni** quan el paper surt tallat per les vores (per exemple, el 1014). La regió és gairebé quadrada, i l'eix llarg de l'el·lipse no indica l'orientació del tiquet.
- **Fons dins de la màscara** quan la taula o la mà són clares i poc saturades (per exemple, el 1000).
- **Lletra massa petita** en imatges de poca resolució (1034, 1041 i 1114).

La versió avançada d'`extensio/` corregeix part d'aquests casos amb Hough i una homografia.
