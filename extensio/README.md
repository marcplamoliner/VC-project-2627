# Extensió: preprocessament avançat, lectura, extracció de dades i classificador

Aquesta carpeta conté la part opcional del projecte, que és independent de la part obligatòria. Només comparteixen la carpeta `Dataset/`. Fa aquests passos:

1. Preprocessa el tiquet amb una versió avançada: gir amb Hough, perspectiva amb una homografia i top-hat.
2. Detecta les línies de text amb la projecció horitzontal i una watershed.
3. Llegeix el text amb OCR i corregeix els tiquets capgirats (180°).
4. Classifica cada línia com a `capcalera`, `article`, `total` o `altres` amb un kNN.
5. Extreu el nom del local, els articles amb el seu preu i el total.
6. Comprova si la suma dels articles coincideix amb el total o amb el subtotal.

## Fitxers

| Fitxer | Funció |
|---|---|
| `pipeline_extensio.m` | Script principal de l'extensió: preprocessament, OCR, línies, classificació, extracció i informe. |
| `preprocessa_tiquet.m` | Preprocessament avançat: màscara, gir amb Hough, perspectiva amb homografia, top-hat i binarització. |
| `detecta_linies.m` | Línies de text per projecció horitzontal i watershed amb marcadors. |
| `dibuixa_linies.m` | Dibuixa les caixes de les línies amb el color de la seva classe. |
| `llegeix_text.m` | OCR sobre el negatiu del top-hat, gir de 180° i lectura de la imatge sencera si el retall llegeix poc. |
| `extreu_dades.m` | Local, articles, total i relació, amb les classes del classificador o amb regles. |
| `descriptors_linies.m` | 277 descriptors per línia: geometria, gris, text i HOG. |
| `entrena_classificador.m` | Script d'entrenament amb SROIE: patrons, MRMR, kNN, validació creuada. Desa `classificador.mat`. |
| `classifica_linies.m` | Aplica `classificador.mat` a les línies d'un tiquet. |
| `etiqueta_linies.m` | Classe correcta de cada línia a partir de l'anotació de SROIE. |
| `porta_caixes.m` | Porta les caixes de l'anotació al tiquet alineat (`transformPointsForward`, P19). |
| `llegeix_anotacio.m` | Llegeix el JSON d'un tiquet de SROIE. |
| `subratlla_dades.m` | Ressalta a la imatge original els camps anotats. |
| `descarrega_sroie.py` | Descarrega exemples de SROIE (imatge i JSON) a `extensio/dataset_anotat/`. |

## Requisits

A més de la Image Processing Toolbox, calen:

- **Computer Vision Toolbox**: `ocr` i `extractHOGFeatures`.
- **Statistics and Machine Learning Toolbox**: `fscmrmr`, `fitcknn` i `confusionchart`. Només fa falta per al classificador.

## Com s'executa

Els tres passos s'executen des de l'arrel del projecte. Els scripts s'han d'executar sencers, no per seccions.

**1. Descarregar exemples anotats (una vegada):**

```
.venv/bin/python extensio/descarrega_sroie.py --n 50 --split train
```

**2. Entrenar el classificador:**

```
matlab -batch "run('extensio/entrena_classificador.m')"
```

Mostra el gràfic MRMR, l'encert de la validació creuada i la matriu de confusió. Després desa `extensio/classificador.mat` i `extensio/patrons_linies.mat`.

**3. Processar els tiquets:**

```
matlab -batch "run('extensio/pipeline_extensio.m')"
```

Si no hi ha `classificador.mat`, l'extracció es fa només amb regles.

| Camp de `cfg` | Per a què serveix |
|---|---|
| `cfg.carpetaEntrada` / `cfg.carpetaSortida` | Per defecte, `Dataset/` i `resultats_extensio/`, totes dues a l'arrel. |
| `cfg.fontText` | `'ocr'` o `'anotacions'` (transcripció del JSON, portada al tiquet alineat). La segona opció serveix per avaluar l'extracció sense els errors de l'OCR. |
| `cfg.usarClassificador` | Si és `false`, l'extracció es fa només amb regles, encara que hi hagi model. |
| `cfg.exemplesSROIE` | Si és més gran que 0, primer es descarrega aquest nombre d'exemples. |
| `cfg.incloureText` | Afegeix a l'informe el text de cada línia amb la seva classe. |
| `cfg.opcionsOCR`, `cfg.opcionsExtraccio` | Paràmetres de `llegeix_text` i d'`extreu_dades`. |

## Sortides (`resultats_extensio/`)

| Fitxer | Contingut |
|---|---|
| `informe_dades.txt` | Resum global i una fitxa per tiquet: local, articles, suma, total, relació, correccions i comparació amb l'anotació. |
| `resum_dades.csv`, `articles.csv` | Una fila per tiquet o per article. `suma_coincideix` val `total`, `subtotal`, `no` o buit. |
| `linies/` | Caixes de les línies amb el color de la classe: verd per a la capçalera, blau per als articles, vermell per al total, gris per a altres i taronja si no hi ha classe. |
| `subratllat/` | Camps anotats ressaltats a les imatges que tenen JSON. |

## Preprocessament avançat (`preprocessa_tiquet.m`)

Millora el preprocessament de la part obligatòria en els casos en què aquell falla:

1. **Màscara del paper.** Fa servir la mateixa blancor V·(1−S) i Otsu, però omple els forats per reconstrucció des de la vora (P8).
2. **Gir amb Hough (P18).** Aplica Canny dins del paper i calcula la mediana dels pics de `hough`. Les vores del paper voten θ ≈ 0° i les línies de text, θ ≈ ±90°. Així funciona encara que el paper surti tallat, que és el cas en què l'eix de l'el·lipse falla.
3. **Perspectiva (P18 i homework 1).** Les quatre vores del paper són rectes de Hough, i les cantonades en són les interseccions. L'homografia es resol amb `A\X`.
4. **Una sola interpolació.** El gir, el retall i la perspectiva s'apliquen amb un únic `imwarp`. La matriu resultant (`res.tform`) serveix per portar les anotacions al tiquet alineat.
5. **Top-hat (P9/P11) i binarització.** Otsu sobre el top-hat, i també mitjana mòbil per blocs.

## Línies de text (`detecta_linies.m`)

Les línies es troben amb la projecció horitzontal, és a dir, la tinta de cada fila. Aquesta projecció se suavitza amb un filtre gaussià i es fa `watershed(-perfil)` amb els H-màxims com a marcadors (P10/P12). Així se separen les línies molt juntes, que a la part obligatòria poden quedar en un mateix bloc.

## Lectura del text (`llegeix_text.m`)

1. L'OCR llegeix el negatiu del top-hat (P3), és a dir, text negre sobre fons blanc uniforme.
2. També es llegeix el tiquet girat 180°. Si aquesta lectura dona un 20 % més de confiança, es giren totes les imatges del tiquet i el gir s'afegeix a `res.tform`.
3. Si el tiquet retallat dona molt poc text, es torna a preprocessar amb `imatgeSencera = true` i es queda la lectura més bona.

Les línies es detecten després d'aquest pas, perquè el tiquet pot haver canviat d'orientació.

## Classificador de línies

- **Descriptors** (`descriptors_linies.m`):
  - 11 geomètrics (P14);
  - 4 estadístiques de gris: mínim, màxim, mitjana i desviació (proposta del professor del 30/11);
  - 10 del text llegit;
  - 252 de HOG (P16), sobre la línia redimensionada a 32×128.
- **Etiquetes** (`etiqueta_linies.m`): les anotacions de SROIE es porten al tiquet alineat. La línia de l'empresa o de l'adreça és `capcalera` i la del total anotat és `total`. SROIE no anota els articles, així que els articles són les línies que les regles troben al text correcte.
- **Entrenament** (`entrena_classificador.m`), com a la P16:
  1. Es construeix la matriu `patrons`.
  2. `fscmrmr` ordena els descriptors i es fan servir els 20 primers, normalitzats.
  3. Es classifica amb `fitcknn` (K = 5).
  4. Es fa una validació creuada de 5 plecs per imatges i es mostra la matriu de confusió.

## Regles d'extracció (`extreu_dades.m`)

- **Imports:** nombres amb dues xifres decimals. S'accepta un espai al costat del punt (`28. 00`).
- **Total:** la línia amb una paraula clau (TOTAL, IMPORTE, SUMA, AMOUNT DUE…) que no sigui subtotal, canvi, impostos, base ni propina. Es pren l'import més gran de la línia. Si no n'hi ha cap, es pren l'import més gran del tiquet, amb confiança baixa.
- **Local:** la línia de lletra més alta de la capçalera, amb forma de paraules i sense codis postals ni telèfons.
- **Articles:** les línies amb preu entre el local i el primer subtotal o total.
- **Relació:** la suma dels articles es compara amb el total i, si no coincideix, amb el subtotal, amb una tolerància de 0,02.

Amb classificador, cada dada es busca a les línies de la seva classe. Si una classe no té cap línia, s'apliquen les regles.

## Estat

El 15/12, amb les 200 imatges i sense classificador, la suma dels articles va quadrar amb el total en 16 tiquets i amb el subtotal en 41. El total es va trobar per paraula clau en 98 tiquets.

El classificador està implementat, però encara no s'ha entrenat amb SROIE.
