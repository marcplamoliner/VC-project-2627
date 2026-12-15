function res = preprocessa_tiquet(im, opc)
%PREPROCESSA_TIQUET  Segmenta, alinea, corregeix la il·luminació i binaritza
%   un tiquet, i en llegeix el text amb OCR. res = preprocessa_tiquet(im, opc)

    if nargin < 2
        opc = struct();
    end
    opc = completaOpcions(opc);
    avisos = {};

    %% 0. Imatge de treball (P2: color i nivell de gris)

    if size(im, 3) == 1
        im = repmat(im, [1 1 3]);
    end
    im = im2double(im(:, :, 1:3));
    [H0, W0, ~] = size(im);

    % Reduïm les imatges molt grans. S guarda aquest canvi d'escala com a
    % matriu, perquè les anotacions es puguin portar al tiquet final.
    f = min(1, opc.midaTreball / max(H0, W0));
    im = imresize(im, f, 'bilinear');
    gris = rgb2gray(im);
    [H, W] = size(gris);
    S = [f 0 0.5 - 0.5*f; 0 f 0.5 - 0.5*f; 0 0 1];

    %% 1. Màscara del paper (P2, P4, P8, P11)

    s = min(1, opc.midaSegmentacio / max(H, W));
    petita = imresize(im, s, 'bilinear');

    % Blancor en HSV: el paper és clar (V alta) i poc saturat (S baixa).
    hsv = rgb2hsv(petita);
    blancor = hsv(:, :, 3) .* (1 - hsv(:, :, 2));
    blancor = medfilt2(blancor, [opc.midaMediana opc.midaMediana], 'symmetric');

    % Otsu (P11)
    bw = im2bw(blancor, graythresh(blancor));

    % Tancament per tapar les lletres (P8/P9)
    r = max(1, round(max(size(bw)) * opc.fraccioEE));
    ee = strel('disk', r);
    bw = imclose(bw, ee);

    % Tancament de forats per reconstrucció (P8): el que no es pot
    % reconstruir des de la vora és un forat dins del paper.
    imn = ~bw;
    mark = imn;
    mark(2:end-1, 2:end-1) = 0;
    rec = imreconstruct(mark, imn);
    forats = imn & ~rec;
    bw = bw | forats;

    % Obertura per tallar unions primes amb el fons (P8/P9)
    bw = imopen(bw, strel('disk', 2 * r));

    % Etiquetatge i regió més gran (P8/P11)
    eti = bwlabel(bw, 8);
    if max(eti(:)) == 0
        mPetita = true(size(bw));
        avisos{end+1} = 'Cap regió detectada: s''usa tota la imatge';
    else
        Dades = regionprops(eti, 'Area');
        [~, iMax] = max([Dades.Area]);
        mPetita = (eti == iMax);
        mPetita = omplePerFilesIColumnes(mPetita);
    end

    % Casos en què no hi ha fons a separar o la detecció no és fiable.
    fraccioPaper = mean(mPetita(:));
    vores = [mean(mPetita(1, :)), mean(mPetita(end, :)), ...
             mean(mPetita(:, 1)), mean(mPetita(:, end))];

    senseFons = false;
    if fraccioPaper > opc.fraccioMaxPaper || sum(vores > 0.5) >= 3
        senseFons = true;
        avisos{end+1} = 'El paper ocupa tota la imatge: no es retalla';
    elseif fraccioPaper < opc.fraccioMinPaper
        senseFons = true;
        avisos{end+1} = sprintf(['Regió massa petita (%.1f%%): ' ...
            'segmentació poc fiable, s''usa tota la imatge'], 100 * fraccioPaper);
    elseif any(vores > 0.5)
        avisos{end+1} = 'La màscara toca una vora de la imatge';
    end
    if senseFons
        mPetita = true(size(mPetita));
    end

    mascara = imresize(double(mPetita), [H W], 'bilinear') > 0.5;

    %% 2. Gir amb la transformada de Hough (P18)

    % Contorns de Canny dins del paper. Les vores llargues del paper són
    % verticals (theta ~ 0) i les línies de text horitzontals (theta ~ ±90).
    grisPetit = imresize(gris, s, 'bilinear');
    mascaraPetita = imresize(double(mascara), size(grisPetit)) > 0.5;
    bwVores = edge(grisPetit, 'canny');
    bwVores = bwVores & imdilate(mascaraPetita, strel('disk', 3));
    bwVores([1:3, end-2:end], :) = false;       % sense la vora de la imatge
    bwVores(:, [1:3, end-2:end]) = false;

    gir = 0;
    if any(bwVores(:))
        [Hh, theta, ~] = hough(bwVores, 'Theta', -90:opc.resolucioGir:90 - opc.resolucioGir);
        P = houghpeaks(Hh, opc.picsGir, 'Threshold', 0.3 * max(Hh(:)));
        angles = theta(P(:, 2));
        % Portem les rectes horitzontals a l'interval [-45, 45]
        angles(angles > 45)  = angles(angles > 45) - 90;
        angles(angles < -45) = angles(angles < -45) + 90;
        if ~isempty(angles)
            gir = median(angles);      % imrotate(im, gir) el posa vertical
        end
    end
    if abs(gir) < opc.girMinim
        gir = 0;
    end

    % Matriu de gir al voltant del centre, amb la sortida ampliada perquè
    % no es perdi cap cantonada (com imrotate 'loose').
    R = matriuGir(gir, H, W);
    midaRot = midaSortida(R, H, W);
    mascaraRot = imwarp(mascara, projtform2d(R), 'nearest', ...
        'OutputView', imref2d(midaRot));

    %% 3. Perspectiva amb Hough i homografia (P18 + homework 1)

    perspectiva = false;
    cantonades = [];
    if ~senseFons && opc.corregeixPerspectiva
        [Hm, midaPersp, cantonades, avis] = homografiaPaper(mascaraRot, opc);
        if ~isempty(avis)
            avisos{end+1} = avis;
        end
        if ~isempty(Hm)
            M = Hm * R;
            midaFinal = midaPersp;
            perspectiva = true;
        end
    end

    if ~perspectiva
        % Retall rectangular amb la capsa de la màscara girada.
        if senseFons
            caixa = [0.5 0.5 midaRot(2) midaRot(1)];
        else
            Dades = regionprops(mascaraRot, 'BoundingBox');
            caixa = Dades(1).BoundingBox;
        end
        T = [1 0 0.5 - caixa(1); 0 1 0.5 - caixa(2); 0 0 1];
        M = T * R;
        midaFinal = [round(caixa(4)) round(caixa(3))];
    end

    % Una sola interpolació des de la imatge de treball (P3, homework 1)
    vista = imref2d(midaFinal);
    tiquet = imwarp(gris, projtform2d(M), 'linear', 'OutputView', vista, ...
        'FillValues', 1);
    mascaraTiquet = imwarp(mascara, projtform2d(M), 'nearest', ...
        'OutputView', vista);

    %% 4. Il·luminació: black top-hat (P9/P11)

    [tiquet, textClar, rTopHat] = topHat(tiquet, mascaraTiquet, opc);

    %% 5. OCR i gir de 180°

    capgirat = false;
    lecturaSencera = false;
    puntsOCR = [NaN NaN];
    lectura = textBuit();

    if opc.executarOCR
        imOCR = imcomplement(textClar);    % negatiu (P3): text negre
        lectura = executaOCR(imOCR, opc);

        if ~lectura.disponible
            avisos{end+1} = ['OCR no disponible (' lectura.error '): ' ...
                'no es comprova el gir de 180°'];
        elseif opc.comprova180
            text180 = executaOCR(rot90(imOCR, 2), opc);
            puntsOCR = [puntuaOCR(lectura), puntuaOCR(text180)];

            if puntsOCR(2) > opc.margeGir180 * puntsOCR(1) && puntsOCR(2) > 0
                capgirat = true;
                [Ht, Wt] = size(tiquet);
                G = [-1 0 Wt + 1; 0 -1 Ht + 1; 0 0 1];   % gir de 180°
                M = G * M;
                tiquet = rot90(tiquet, 2);
                textClar = rot90(textClar, 2);
                mascaraTiquet = rot90(mascaraTiquet, 2);
                lectura = text180;
                avisos{end+1} = 'Tiquet capgirat: s''ha girat 180°';
            end
        end

        % Segmentació dubtosa: si el tiquet gairebé no té text llegible,
        % es llegeix la imatge sencera i es queda la millor lectura.
        if lectura.disponible && ~senseFons && ...
                puntuaOCR(lectura) < opc.puntsMinOCR
            mascaraSencera = true(size(gris));
            [grisNet, textSencer, ~] = topHat(gris, mascaraSencera, opc);
            lecturaS = executaOCR(imcomplement(textSencer), opc);
            if puntuaOCR(lecturaS) > puntuaOCR(lectura)
                lectura = lecturaS;
                tiquet = grisNet;
                textClar = textSencer;
                mascaraTiquet = mascaraSencera;
                M = eye(3);
                lecturaSencera = true;
                capgirat = false;
                avisos{end+1} = ['Poc text al tiquet retallat: s''ha ' ...
                    'llegit la imatge sencera'];
            end
        end
    end

    %% 6. Binarització (P11)

    % Otsu sobre el top-hat, com als grans d'arròs (P11). El contrast ja
    % s'ha estirat a topHat: les taques molt clares del fons no pugen el
    % llindar.
    pixelsPaper = textClar(mascaraTiquet);
    if isempty(pixelsPaper)
        pixelsPaper = textClar(:);
    end
    llindarGlobal = graythresh(pixelsPaper);
    textGlobal = ~im2bw(textClar, llindarGlobal);    % blanc = paper
    textGlobal(~mascaraTiquet) = true;

    % Mitjana mòbil per blocs (exercici de la P11).
    textBlocs = binaritzaPerBlocs(tiquet, mascaraTiquet, opc);

    %% Sortida

    res.mascara       = mascara;
    res.tiquet        = tiquet;
    res.mascaraTiquet = mascaraTiquet;
    res.textClar      = textClar;
    res.textGlobal    = textGlobal;
    res.textBlocs     = textBlocs;
    res.text          = lectura;

    % Transformació de la imatge original al tiquet. Amb
    % transformPointsForward (P19) s'hi poden portar les anotacions.
    res.tform = projtform2d(M * S);

    res.info.midaOriginal   = [H0 W0];
    res.info.escalaTreball  = f;
    res.info.senseFons      = senseFons;
    res.info.fraccioPaper   = fraccioPaper;
    res.info.gir            = gir;
    res.info.perspectiva    = perspectiva;
    res.info.cantonades     = cantonades;
    res.info.capgirat       = capgirat;
    res.info.lecturaSencera = lecturaSencera;
    res.info.puntsOCR       = puntsOCR;
    res.info.radiTopHat     = rTopHat;
    res.info.llindarGlobal  = llindarGlobal;
    res.info.midaBloc       = opc.midaBloc;
    res.info.diferencia     = opc.diferencia;
    res.info.matriu         = M * S;
    res.info.avisos         = avisos;
end


%% ------------------------------------------------------------------------
%% Opcions

function opc = completaOpcions(opc)
    defecte = opcionsPerDefecte();
    camps = fieldnames(defecte);
    for i = 1:numel(camps)
        if ~isfield(opc, camps{i})
            opc.(camps{i}) = defecte.(camps{i});
        end
    end
end

function d = opcionsPerDefecte()
    d.midaTreball     = 1600;   % costat llarg màxim de la imatge de treball

    % Segmentació del paper
    d.midaSegmentacio = 800;    % costat llarg de la imatge reduïda (px)
    d.midaMediana     = 5;      % filtre de mediana sobre la blancor (P4)
    d.fraccioEE       = 1/150;  % radi del disc respecte del costat llarg
    d.fraccioMaxPaper = 0.85;   % per sobre: el paper omple la imatge
    d.fraccioMinPaper = 0.05;   % per sota: segmentació poc fiable

    % Gir (Hough)
    d.picsGir         = 20;     % pics de Hough que voten l'angle
    d.girMinim        = 0.5;    % graus: per sota no es gira
    d.resolucioGir    = 0.25;   % graus entre valors de theta de Hough

    % Perspectiva (Hough + homografia)
    d.corregeixPerspectiva = true;
    d.picsVores       = 12;     % pics de Hough sobre el contorn del paper
    d.toleranciaVora  = 20;     % graus respecte de vertical/horitzontal
    d.separacioVores  = 0.5;    % fracció de la mida entre vores oposades
    d.ajustQuadMin    = 0.92;   % àrea del quadrilàter / àrea de la màscara
    d.ajustQuadMax    = 1.05;
    d.distorsioMin    = 0.02;   % diferència relativa entre costats oposats
    d.angleMin        = 1;      % graus d'inclinació d'un costat

    % Il·luminació (top-hat)
    d.fraccioTopHat   = 1/60;   % radi del disc respecte de l'amplada

    % OCR i gir de 180°
    d.executarOCR     = true;
    d.comprova180     = true;
    d.ampladaOCR      = 1200;   % s'amplia el tiquet fins a aquesta amplada
    d.idiomaOCR       = '';     % '' = model per defecte de ocr
    d.margeGir180     = 1.2;    % la puntuació girada ha de ser un 20% més alta
    d.puntsMinOCR     = 5;      % per sota: es llegeix la imatge sencera

    % Binarització per blocs (P11, valors del 27/11)
    d.midaBloc        = 20;     % px
    d.diferencia      = 0.04;   % llindar = mitjana - diferència
    d.desvMinBloc     = 0.02;   % per sota: bloc uniforme, es deixa blanc
    d.fraccioMinBloc  = 0.25;   % per sota: el bloc no es binaritza
end


%% ------------------------------------------------------------------------
%% Segmentació

function m = omplePerFilesIColumnes(m)
    % Omplim els buits entre el primer i l'últim píxel de cada fila i
    % després de cada columna (versió del 27/11).
    for fila = 1:size(m, 1)
        columnes = find(m(fila, :));
        if ~isempty(columnes)
            m(fila, columnes(1):columnes(end)) = true;
        end
    end
    for columna = 1:size(m, 2)
        files = find(m(:, columna));
        if ~isempty(files)
            m(files(1):files(end), columna) = true;
        end
    end
end


%% ------------------------------------------------------------------------
%% Transformacions geomètriques

function R = matriuGir(gir, H, W)
    % Gir antihorari de "gir" graus al voltant del centre (com imrotate).
    c = [(W + 1) / 2; (H + 1) / 2];
    T1 = [1 0 -c(1); 0 1 -c(2); 0 0 1];
    G  = [cosd(gir) sind(gir) 0; -sind(gir) cosd(gir) 0; 0 0 1];
    R  = G * T1;
    % Desplacem perquè la primera fila i columna de la sortida siguin 1.
    cant = R * [1 W W 1; 1 1 H H; 1 1 1 1];
    R = [1 0 1 - min(cant(1, :)); 0 1 1 - min(cant(2, :)); 0 0 1] * R;
end

function mida = midaSortida(M, H, W)
    cant = M * [1 W W 1; 1 1 H H; 1 1 1 1];
    cant = cant(1:2, :) ./ cant(3, :);
    mida = [ceil(max(cant(2, :))) ceil(max(cant(1, :)))];
end

function [Hm, mida, quad, avis] = homografiaPaper(mascaraRot, opc)
    % Les quatre vores del paper són rectes de Hough del contorn (P18). Les
    % cantonades són les interseccions i l'homografia es resol amb A\X com
    % la transformació afí del homework 1.
    Hm = [];
    mida = [];
    quad = [];
    avis = '';
    [Hr, Wr] = size(mascaraRot);

    % Contorn intern (residu de l'erosió, P6), sense la vora de la imatge:
    % si el paper surt tallat, aquella vora no és del paper.
    vora = mascaraRot & ~imerode(mascaraRot, strel('disk', 1));
    vora([1:2, end-1:end], :) = false;
    vora(:, [1:2, end-1:end]) = false;
    if ~any(vora(:))
        return;
    end

    [Hh, theta, rho] = hough(vora);
    P = houghpeaks(Hh, opc.picsVores, 'Threshold', 0.2 * max(Hh(:)));
    th = theta(P(:, 2));
    rh = rho(P(:, 1));

    % Rectes gairebé verticals (theta ~ 0) i gairebé horitzontals (~ ±90).
    vert = find(abs(th) < opc.toleranciaVora);
    horiz = find(abs(th) > 90 - opc.toleranciaVora);
    if numel(vert) < 2 || numel(horiz) < 2
        avis = 'No es veuen les quatre vores del paper: retall rectangular';
        return;
    end

    % Posició de cada recta al mig de la imatge (coordenades amb origen 0).
    xv = (rh(vert) - (Hr / 2) * sind(th(vert))) ./ cosd(th(vert));
    yh = (rh(horiz) - (Wr / 2) * cosd(th(horiz))) ./ sind(th(horiz));
    [~, iE] = min(xv);  [~, iD] = max(xv);
    [~, iS] = min(yh);  [~, iI] = max(yh);
    if xv(iD) - xv(iE) < opc.separacioVores * Wr || ...
            yh(iI) - yh(iS) < opc.separacioVores * Hr
        avis = 'Vores del paper massa juntes: retall rectangular';
        return;
    end
    esq = vert(iE); dre = vert(iD); sup = horiz(iS); inf = horiz(iI);

    % Cantonades: TL, TR, BR, BL (coordenades d'imatge, origen 1)
    quad = [interseccio(th(esq), rh(esq), th(sup), rh(sup));
            interseccio(th(dre), rh(dre), th(sup), rh(sup));
            interseccio(th(dre), rh(dre), th(inf), rh(inf));
            interseccio(th(esq), rh(esq), th(inf), rh(inf))];

    % El quadrilàter ha d'explicar la màscara (si no: dits, plecs, fons).
    ajust = polyarea(quad(:, 1), quad(:, 2)) / nnz(mascaraRot);
    if ajust < opc.ajustQuadMin || ajust > opc.ajustQuadMax
        avis = sprintf(['La màscara no s''ajusta a un quadrilàter (%.2f): ' ...
            'retall rectangular'], ajust);
        quad = [];
        return;
    end

    TL = quad(1, :); TR = quad(2, :); BR = quad(3, :); BL = quad(4, :);
    ampleSup = norm(TR - TL);  ampleInf = norm(BR - BL);
    altEsq   = norm(BL - TL);  altDre   = norm(BR - TR);

    % Només deformem si cal: costats oposats diferents o costats inclinats.
    distorsio = max(abs(ampleSup - ampleInf) / max(ampleSup, ampleInf), ...
                    abs(altEsq - altDre) / max(altEsq, altDre));
    angles = [atan2d(TR(2) - TL(2), TR(1) - TL(1)), ...
              atan2d(BR(2) - BL(2), BR(1) - BL(1)), ...
              atan2d(BL(1) - TL(1), BL(2) - TL(2)), ...
              atan2d(BR(1) - TR(1), BR(2) - TR(2))];
    if distorsio < opc.distorsioMin && max(abs(angles)) < opc.angleMin
        quad = [];
        return;   % ja és un rectangle: retall rectangular
    end

    % Rectangle de destí amb els costats més llargs.
    Wd = max(2, round(max(ampleSup, ampleInf)));
    Hd = max(2, round(max(altEsq, altDre)));
    desti = [1 1; Wd 1; Wd Hd; 1 Hd];

    Hm = homografia(quad, desti);
    mida = [Hd Wd];
end

function p = interseccio(t1, r1, t2, r2)
    % Punt on es tallen dues rectes x*cos(t) + y*sin(t) = rho (origen 0).
    A = [cosd(t1) sind(t1); cosd(t2) sind(t2)];
    xy = A \ [r1; r2];
    p = xy' + 1;
end

function Hm = homografia(orig, desti)
    % Com al homework 1, però amb 4 parelles de punts i 8 incògnites:
    %   u = (h1 x + h2 y + h3) / (h7 x + h8 y + 1)
    %   v = (h4 x + h5 y + h6) / (h7 x + h8 y + 1)
    A = zeros(8, 8);
    X = zeros(8, 1);
    for i = 1:4
        x = orig(i, 1);  y = orig(i, 2);
        u = desti(i, 1); v = desti(i, 2);
        A(2*i - 1, :) = [x y 1 0 0 0 -u*x -u*y];
        A(2*i, :)     = [0 0 0 x y 1 -v*x -v*y];
        X(2*i - 1) = u;
        X(2*i)     = v;
    end
    h = A \ X;
    Hm = [h(1) h(2) h(3); h(4) h(5) h(6); h(7) h(8) 1];
end


%% ------------------------------------------------------------------------
%% Il·luminació

function [tiquet, textClar, r] = topHat(tiquet, mascaraTiquet, opc)
    % El text és fosc sobre paper clar: el tancament (P8/P9) treu el text i
    % deixa el fons amb les ombres; la diferència és el text, clar sobre
    % negre i sense les variacions d'il·luminació (black top-hat).
    r = max(3, round(size(tiquet, 2) * opc.fraccioTopHat));
    ee = strel('disk', r);
    fons = imclose(tiquet, ee);
    textClar = imsubtract(fons, tiquet);
    textClar(~mascaraTiquet) = 0;
    tiquet(~mascaraTiquet) = 1;

    % Estirem el contrast (P3): el 0,5% més clar passa a 1. Sense això,
    % unes poques taques molt clares (vores, dits) fan que el text normal
    % quedi fosc i Otsu el perdi.
    pixels = textClar(mascaraTiquet);
    if ~isempty(pixels)
        limits = stretchlim(pixels(:), [0 0.995]);
        if limits(2) > limits(1)
            textClar = imadjust(textClar, limits, [0 1]);
        end
    end
end


%% ------------------------------------------------------------------------
%% OCR

function t = textBuit()
    t = struct('paraules', {cell(0, 1)}, 'caixes', zeros(0, 4), ...
        'confiances', zeros(0, 1), 'disponible', false, 'error', '');
end

function t = executaOCR(I, opc)
    % Llegeix el text i retorna les caixes en coordenades del tiquet, amb
    % origen 0 i [x0 y0 x1 y1], el mateix format que les anotacions.
    t = textBuit();

    f = max(1, opc.ampladaOCR / size(I, 2));
    Iocr = im2uint8(I);
    if f > 1
        Iocr = imresize(Iocr, f);
    end

    try
        if isempty(opc.idiomaOCR)
            r = ocr(Iocr);
        else
            r = ocr(Iocr, 'Language', opc.idiomaOCR);
        end
    catch ME
        t.error = ME.message;
        return;
    end

    t.disponible = true;
    paraules = r.Words;
    if isempty(paraules)
        return;
    end
    caixesOCR = double(r.WordBoundingBoxes);          % [x y w h], origen 1
    confiances = double(r.WordConfidences);

    valides = ~cellfun(@(p) isempty(strtrim(p)), paraules);
    paraules = paraules(valides);
    caixesOCR = caixesOCR(valides, :);
    confiances = confiances(valides);

    t.paraules = paraules(:);
    t.caixes = [caixesOCR(:, 1) - 1, caixesOCR(:, 2) - 1, ...
                caixesOCR(:, 1) - 1 + caixesOCR(:, 3), ...
                caixesOCR(:, 2) - 1 + caixesOCR(:, 4)] / f;
    t.confiances = confiances(:);
end

function p = puntuaOCR(t)
    % Suma de confiances de les paraules amb almenys tres lletres o xifres.
    % El text capgirat dona paraules estranyes amb confiança baixa.
    if ~t.disponible || isempty(t.paraules)
        p = 0;
        return;
    end
    nAlfa = cellfun(@(s) sum(isstrprop(s, 'alphanum')), t.paraules);
    p = sum(t.confiances(nAlfa >= 3));
end


%% ------------------------------------------------------------------------
%% Binarització per blocs (mitjana mòbil, P11)

function textBlocs = binaritzaPerBlocs(tiquet, mascaraTiquet, opc)
    % Per a cada bloc es compara cada píxel amb la mitjana local.
    midaBloc = opc.midaBloc;
    [files, cols] = size(tiquet);
    textBlocs = true(files, cols);

    for x = 1:midaBloc:files
        for y = 1:midaBloc:cols
            x_fi = min(x + midaBloc - 1, files);
            y_fi = min(y + midaBloc - 1, cols);

            regio = tiquet(x:x_fi, y:y_fi);
            mascaraRegio = mascaraTiquet(x:x_fi, y:y_fi);
            pixels = regio(mascaraRegio);

            % Fons, poc paper o bloc uniforme: es deixa blanc.
            if numel(pixels) < opc.fraccioMinBloc * numel(regio) || ...
                    std(pixels) < opc.desvMinBloc
                continue;
            end

            promig = mean(pixels);
            resultat = regio >= promig - opc.diferencia;
            resultat(~mascaraRegio) = true;
            textBlocs(x:x_fi, y:y_fi) = resultat;
        end
    end
end
