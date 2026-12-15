# Projecte de Visió per Computador: lectura de tiquets

L'objectiu és trobar, a partir de fotos de tiquets, el nom del local, els articles amb el seu preu i el total, i relacionar-los: comprovar si la suma dels articles coincideix amb el total o amb el subtotal.

Cada fase fa servir les tècniques de les pràctiques de l'assignatura (la taula del final indica a quina pràctica correspon cada una). L'OCR de MATLAB només s'utilitza per llegir el text. Totes les fases anteriors són tractament d'imatge, i les dades s'interpreten amb un classificador i amb regles.

```
foto → màscara del paper → gir (Hough) → perspectiva (Hough + homografia)
     → top-hat (il·luminació) → Otsu → línies de text (projecció + watershed)
     → OCR → descriptors de cada línia → classificador (kNN)
     → local, articles, total i relació
```

## Fitxers

| Fitxer | Funció |
|---|---|
| `pipeline.m` | Controlador. Recorre les imatges d'una carpeta i hi executa totes les fases. |
| `preprocessa_tiquet.m` | Màscara del paper, gir, perspectiva, top-hat, OCR, gir de 180° i binarització. |
| `detecta_linies.m` | Línies de text per morfologia, projecció horitzontal i watershed. |
| `descriptors_linies.m` | Vector de característiques de cada línia: geometria, text i HOG. |
| `entrena_classificador.m` | Script d'entrenament: patrons, MRMR, kNN i validació creuada. Desa `classificador.mat`. |
| `classifica_linies.m` | Aplica el model a les línies d'un tiquet. |
| `etiqueta_linies.m` | Classe correcta de cada línia a partir de l'anotació de SROIE (per a l'entrenament). |
| `extreu_dades.m` | Local, articles, total i relació, amb les classes del classificador o amb regles. |
| `porta_caixes.m` | Porta caixes de la imatge original al tiquet alineat (`transformPointsForward`). |
| `llegeix_anotacio.m` | Llegeix el JSON d'un tiquet anotat de SROIE. |
| `subratlla_dades.m` | Ressalta a la imatge original els camps anotats. |
| `descarrega_sroie.py` | Descarrega exemples de SROIE com a imatge i JSON. |
| `Dataset/` | 200 fotos (1000–1199) sense anotacions. |

## Requisits

Cal MATLAB R2026a, la mateixa versió que les pràctiques, amb aquestes toolboxes:

- **Image Processing Toolbox**: preprocessament i morfologia.
- **Computer Vision Toolbox**: `ocr` i `extractHOGFeatures`.
- **Statistics and Machine Learning Toolbox**: `fscmrmr`, `fitcknn` i `confusionchart`. Només calen per al classificador.

Python només es fa servir per descarregar SROIE.

## Com s'executa

**1. Descarregar exemples anotats (una vegada):**

```
.venv/bin/python descarrega_sroie.py --n 50 --split train --sortida dataset_anotat
```

També es pot fer des de `pipeline.m`, amb `cfg.exemplesSROIE = 50`.

**2. Entrenar el classificador:**

```
matlab -batch "entrena_classificador"
```

Desa `classificador.mat` i `patrons_linies.mat`, i mostra el gràfic MRMR, l'encert de la validació creuada i la matriu de confusió.

**3. Processar els tiquets:** ajusta la secció 0 de `pipeline.m` i executa'l:

```
matlab -batch "pipeline"
```

Si no hi ha `classificador.mat`, l'extracció es fa només amb regles.

### Configuració (`cfg`, secció 0 de `pipeline.m`)

| Camp | Per a què serveix |
|---|---|
| `cfg.carpetaEntrada` / `cfg.carpetaSortida` | Carpeta d'imatges i carpeta de resultats. |
| `cfg.fontText` | `'ocr'` o `'anotacions'` (transcripció del JSON, portada al tiquet alineat). La segona opció serveix per avaluar l'extracció sense errors d'OCR. |
| `cfg.usarClassificador` / `cfg.fitxerClassificador` | Indiquen si es fa servir el model i on és. |
| `cfg.exemplesSROIE` | Si és més gran que 0, primer es descarrega aquest nombre d'exemples. |
| `cfg.desarFigures` / `cfg.incloureText` | Figura resum per imatge i text llegit a l'informe (amb la classe de cada línia). |
| `cfg.opcions`, `cfg.opcionsLinies`, `cfg.opcionsExtraccio` | Paràmetres de cada fase. Els valors per defecte estan comentats a cada fitxer. |

## Sortides (`resultats/`)

| Fitxer | Contingut |
|---|---|
| `informe_dades.txt` | Resum global i una fitxa per tiquet: local, articles, suma, total, relació, correccions, avisos i comparació amb l'anotació. |
| `resum_dades.csv`, `articles.csv` | Una fila per tiquet o per article. `suma_coincideix` val `total`, `subtotal`, `no` o buit. |
| `resum_preprocessament.csv` | Gir, perspectiva, 180°, nombre de línies i avisos de cada imatge. |
| `preprocessament/` | Per a cada tiquet: `_mascara`, `_tiquet`, `_otsu`, `_blocs`, `_linies` (caixes amb el color de la classe: verd per a capçalera, blau per a article, vermell per a total i gris per a altres) i `_info.json` (inclou la matriu de la transformació). |
| `subratllat/` | Camps anotats ressaltats a les imatges que tenen JSON. |

## 1. Preprocessament (`preprocessa_tiquet.m`)

1. **Imatge de treball.** Si la imatge és més gran de 1600 px, es redueix. El canvi d'escala es guarda com a matriu per poder-lo compondre amb la resta de transformacions.
2. **Màscara del paper.** Es calcula la blancor V·(1−S) en HSV (P2), amb un filtre de mediana (P4) i un llindar d'Otsu amb `im2bw` (P11). Després es fa un tancament (P8/P9), s'omplen els forats per reconstrucció des de la vora (P8, «tancament de forats»), es fa una obertura i es queda la regió més gran amb `bwlabel` i `regionprops` (P8/P11).
3. **Gir amb Hough (P18).** S'aplica Canny dins del paper, `hough` amb una resolució de 0,25° i `houghpeaks`. Les vores llargues del paper voten θ ≈ 0, i les línies de text, θ ≈ ±90°, que es porten a l'interval [−45°, 45°]. El gir és la mediana dels pics, i funciona encara que el paper surti tallat per les vores.
4. **Perspectiva amb Hough i homografia (P18 i homework 1).** Les quatre vores del paper són rectes de Hough del contorn de la màscara (residu de l'erosió, P6), sense comptar les vores de la imatge. Les cantonades són les interseccions de les rectes. L'homografia es resol amb `A\X`, com la transformació afí del homework 1, però amb quatre punts i vuit incògnites. Si no es veuen les quatre vores, o el quadrilàter no explica la màscara, es fa un retall rectangular.
5. **Una sola interpolació.** El gir, el retall i la perspectiva es multipliquen en una sola matriu, i s'aplica un únic `imwarp` amb `imref2d` com a `OutputView` (P3 i homework 1). La matriu total, que inclou l'escala, es retorna a `res.tform`.
6. **Il·luminació: black top-hat (P9/P11).** `imclose(tiquet, disc) − tiquet`. El tancament treu el text i deixa el fons amb les ombres, i en restar-lo queda el text clar sobre negre i sense ombres. Després s'estira el contrast (P3).
7. **OCR i 180°.** L'OCR rep el negatiu del top-hat (P3), és a dir, text negre sobre blanc. Es prova també el tiquet girat 180° i es queda l'orientació que llegeix amb més confiança. Si el tiquet retallat gairebé no té text, es llegeix la imatge sencera.
8. **Binarització (P11).** Otsu sobre el top-hat, com als grans d'arròs, i mitjana mòbil per blocs, com a l'exercici de la P11.

## 2. Línies de text (`detecta_linies.m`)

1. Etiquetatge i neteja per àrea i alçada: es treuen els punts de soroll i les taques grans (P8/P11).
2. **Blocs de text:** tancament amb un rectangle horitzontal d'1,2 vegades l'alçada de la lletra (P9/P10). Uneix les lletres i les paraules, però no la descripció amb el preu.
3. **Línies:** projecció horitzontal (tinta de cada fila), suavitzada amb un filtre gaussià (P4). Cada línia és un pic del perfil. Com a la P12 per separar cèl·lules que es toquen, es fa `watershed(-perfil)` amb marcadors H-màxims (`imextendedmax`, P10/P12). Així es tallen les valls entre línies encara que no arribin a zero.

## 3. Classificador de línies

**Classes:** `capcalera` (nom i adreça), `article`, `total` i `altres`.

**Descriptors de cada línia** (`descriptors_linies.m`):

- **Geomètrics (P14):** posició vertical, ordre, extrems esquerre i dret, amplada, alçada relativa, elongació, densitat de tinta, nombre de blocs, espai màxim entre blocs i amplada de l'últim bloc.
- **Estadístiques de gris** (la proposta del professor del 30/11): mínim, màxim, mitjana i desviació del gris del fragment.
- **Del text llegit:** nombre de paraules, confiança de l'OCR, proporció de xifres i majúscules, si acaba en preu i si conté una paraula clau de total, subtotal, exclosa, de capçalera o d'adreça.
- **HOG de la línia (P16):** sobre el top-hat redimensionat a 32×128, amb cel·les de 16×16 px.

**Etiquetes** (`etiqueta_linies.m`): les anotacions de SROIE es porten al tiquet alineat amb `transformPointsForward` (P19). Les línies que formen part de l'empresa o l'adreça anotades són `capcalera`. El total és la línia que conté el total anotat. SROIE no anota els articles, així que els articles són les línies que les regles d'extracció troben sobre la transcripció correcta, sense errors d'OCR.

**Entrenament** (`entrena_classificador.m`), seguint la P16:

1. Matriu `patrons` amb les característiques i les etiquetes.
2. `fscmrmr` per ordenar les característiques per significança, amb el seu gràfic de barres.
3. Es trien les 20 més significatives, normalitzades.
4. `fitcknn` amb K = 5.
5. Validació creuada de 5 plecs **per imatges** (les línies d'una mateixa imatge no poden estar a l'entrenament i a la prova alhora) i matriu de confusió.

**Ús** (`extreu_dades.m`): amb classificador, el total es busca a les línies `total`, el local a les línies `capcalera` i els articles a les línies `article`. Si no hi ha cap línia d'una classe, s'apliquen les regles.

## 4. Regles d'extracció (`extreu_dades.m`)

Són la verificació del resultat i l'alternativa quan no hi ha model:

- **Imports:** dues xifres decimals; s'accepta un espai al costat del punt (`28. 00`).
- **Total:** paraula clau multiidioma (es descarten subtotal, canvi, impostos, base i propines). Es pren l'import més gran de la línia.
- **Subtotal:** el primer.
- **Local:** la línia de lletra més alta de la capçalera, amb forma de paraules i sense codis postals ni telèfons.
- **Articles:** línies amb preu entre el local i el primer subtotal o total.
- **Relació:** suma dels articles comparada amb el total i, si no coincideix, amb el subtotal (tolerància de 0,02).

## Correspondència amb les pràctiques

| Pràctica | Tècnica | On s'utilitza |
|---|---|---|
| P2 | RGB → gris, HSV | Imatge de treball, blancor del paper |
| P3 | Negatiu, estirament de contrast, `imwarp` | Imatge per a l'OCR, transformació única |
| Homework 1 | Transformació calculada amb `A\X`, `imref2d` | Homografia de la perspectiva |
| P4 | Mediana, filtre gaussià | Blancor, perfil de les línies |
| P6 | Residu de l'erosió (contorn) | Contorn del paper per a Hough |
| P8 | Reconstrucció, obertura i tancament, etiquetatge | Màscara del paper, neteja del text |
| P9/P10 | Top-hat, tancament amb rectangle, H-màxims | Il·luminació, blocs, marcadors |
| P11 | Otsu, mitjana mòbil, `regionprops` | Màscara, binarització |
| P12 | Canny, watershed amb marcadors | Gir, separació de línies |
| P14 | Descriptors de regió | Descriptors geomètrics de cada línia |
| P16 | Patrons, `fscmrmr`, HOG | Classificador |
| P18 | `hough`, `houghpeaks` | Gir i vores del paper |
| P19 | `transformPointsForward` | Anotacions portades al tiquet alineat |

## Estat (14/12)

El codi s'ha provat amb **Octave 8.4 + Tesseract 5**, perquè no hi havia MATLAB amb les toolboxes. S'han fet servir versions mínimes de les funcions que Octave no té, i alguna adaptació provisional, tot fora del projecte. **Encara no s'ha executat amb MATLAB.**

Resultats amb 24 fotos de `Dataset/` (OCR, sense classificador):

| | Versió del 14/12 (migdia) | Versió nova |
|---|---|---|
| Errors d'execució | 0 | 0 |
| Total amb paraula clau | 9 | 13 |
| Suma = total o subtotal | 11 | 12 |

El gir amb Hough corregeix la 1014 i la 1158, que abans es giraven entre 14° i 31°. Amb el top-hat, la 1001 ja es llegeix.

L'entrenament s'ha provat de principi a fi amb anotacions falses, només per comprovar que el codi s'executa. Encara no hi ha cap encert real: cal SROIE.

### Casos que fallen (documentats, sense codi específic)

- **1000 i 1158**: la màscara inclou un tros de fons (taula, tassa). No es veuen les quatre vores, i la 1158 queda amb perspectiva. Llavors algunes línies queden inclinades i se'n barregen dues.
- **1034, 1041 i 1114**: són la mateixa imatge repetida (250×250 px), i la lletra és massa petita per a l'OCR.
- **1000**: l'OCR no llegeix «GREEN FIELD» (lletra estreta) i llegeix «$6 58».
- **1005 i 1002**: imports mal llegits que l'extracció pren com a total.
- **Línies**: amb el paper molt arrugat, la línia de text es corba i la projecció pot ajuntar dues línies.

### Pendent

- Executar-ho amb MATLAB (cal instal·lar les tres toolboxes).
- Descarregar SROIE (50–100 tiquets), entrenar i documentar l'encert i la matriu de confusió.
- Comparar l'extracció amb regles i amb classificador (`cfg.usarClassificador`).
- Escriure la memòria final.
