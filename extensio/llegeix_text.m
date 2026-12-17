function res = llegeix_text(res, im, opc, opcPre)
%LLEGEIX_TEXT  Llegeix el text del tiquet amb OCR i corregeix el gir de 180°.
%   res = llegeix_text(res, im, opc, opcPre). res és la sortida de
%   preprocessa_tiquet; im, la imatge original; opcPre, les opcions que es
%   van passar a preprocessa_tiquet. Afegeix res.text (paraules, caixes
%   [x0 y0 x1 y1] amb origen 0 i confiances) i, si cal girar el tiquet,
%   gira totes les imatges de res i actualitza res.tform.

    if nargin < 3
        opc = struct();
    end
    if nargin < 4
        opcPre = struct();
    end
    opc = completaOpcions(opc);

    res.info.capgirat = false;
    res.info.lecturaSencera = false;
    res.info.puntsOCR = [NaN NaN];

    %% 1. Lectura del negatiu del top-hat (P3): text negre sobre blanc

    imOCR = imcomplement(res.textClar);
    lectura = executaOCR(imOCR, opc);

    if ~lectura.disponible
        res.info.avisos{end+1} = ['OCR no disponible (' lectura.error ')'];
        res.text = lectura;
        return;
    end

    %% 2. Gir de 180°: es llegeix el tiquet girat i es compara la confiança

    if opc.comprova180
        lectura180 = executaOCR(rot90(imOCR, 2), opc);
        res.info.puntsOCR = [puntuaOCR(lectura), puntuaOCR(lectura180)];

        if res.info.puntsOCR(2) > opc.margeGir180 * res.info.puntsOCR(1) && ...
                res.info.puntsOCR(2) > 0
            res = gira180(res);
            lectura = lectura180;
            res.info.avisos{end+1} = 'Tiquet capgirat: s''ha girat 180°';
        end
    end

    %% 3. Segmentació dubtosa: es llegeix la imatge sencera

    % Si el tiquet retallat gairebé no té text llegible (la màscara ha
    % agafat el fons o el gir ha sortit malament), es torna a preprocessar
    % sense retall ni gir i es queda la lectura amb més confiança.
    if ~res.info.senseFons && puntuaOCR(lectura) < opc.puntsMinOCR
        opcSencera = opcPre;
        opcSencera.imatgeSencera = true;
        resS = preprocessa_tiquet(im, opcSencera);
        lecturaS = executaOCR(imcomplement(resS.textClar), opc);
        if puntuaOCR(lecturaS) > puntuaOCR(lectura)
            avisos = [res.info.avisos, {['Poc text al tiquet retallat: ' ...
                's''ha llegit la imatge sencera']}];
            res = resS;
            res.info.avisos = avisos;
            res.info.capgirat = false;
            res.info.lecturaSencera = true;
            res.info.puntsOCR = [puntuaOCR(lecturaS), NaN];
            lectura = lecturaS;
        end
    end

    res.text = lectura;
end


%% ------------------------------------------------------------------------

function opc = completaOpcions(opc)
    d.comprova180 = true;
    d.ampladaOCR  = 1200;   % s'amplia el tiquet fins a aquesta amplada
    d.idiomaOCR   = '';     % '' = model per defecte de ocr
    d.margeGir180 = 1.2;    % la puntuació girada ha de ser un 20% més alta
    d.puntsMinOCR = 5;      % per sota: es llegeix la imatge sencera
    camps = fieldnames(d);
    for i = 1:numel(camps)
        if ~isfield(opc, camps{i})
            opc.(camps{i}) = d.(camps{i});
        end
    end
end

function res = gira180(res)
    % Gira 180° totes les imatges del tiquet i afegeix el gir a la
    % transformació, perquè les anotacions continuïn coincidint.
    [Ht, Wt] = size(res.tiquet);
    G = [-1 0 Wt + 1; 0 -1 Ht + 1; 0 0 1];
    res.tiquet        = rot90(res.tiquet, 2);
    res.mascaraTiquet = rot90(res.mascaraTiquet, 2);
    res.textClar      = rot90(res.textClar, 2);
    res.textGlobal    = rot90(res.textGlobal, 2);
    res.textBlocs     = rot90(res.textBlocs, 2);
    res.info.matriu   = G * res.info.matriu;
    res.tform         = projtform2d(res.info.matriu);
    res.info.capgirat = true;
end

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
