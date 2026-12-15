function [X, noms, textLinies, liniaParaula] = descriptors_linies(linies, res, paraules, caixes, opcExtraccio)
%DESCRIPTORS_LINIES  Vector de característiques de cada línia de text.
%   [X, noms, textLinies, liniaParaula] = descriptors_linies(linies, res,
%   paraules, caixes). Una fila per línia: descriptors geomètrics (P14),
%   estadístiques de gris (proposta del 30/11), descriptors del text llegit
%   i HOG (P16). liniaParaula diu a quina línia
%   pertany cada paraula (0 si cap).

    if nargin < 5
        opcExtraccio = struct();
    end
    [Ht, Wt] = size(res.tiquet);
    nL = numel(linies);
    midaHOG = [32 128];
    celaHOG = [16 16];

    nomsGeom = {'posicioY', 'ordre', 'esquerra', 'dreta', 'amplada', ...
        'alcadaRel', 'elongacio', 'densitat', 'nBlocs', 'buitMax', ...
        'ampladaUltimBloc'};
    nomsGris = {'grisMin', 'grisMax', 'grisMitjana', 'grisDesv'};
    nomsText = {'nParaules', 'confianca', 'fraccioDigits', 'fraccioMajuscules', ...
        'tePreu', 'clauTotal', 'clauSubtotal', 'exclosa', 'meta', 'adreca'};
    nHOG = numel(extractHOGFeatures(zeros(midaHOG), 'CellSize', celaHOG));
    nomsHOG = arrayfun(@(k) sprintf('hog%d', k), 1:nHOG, 'UniformOutput', false);
    noms = [nomsGeom, nomsGris, nomsText, nomsHOG];

    X = zeros(nL, numel(noms));
    textLinies = cell(nL, 1);
    liniaParaula = zeros(numel(paraules), 1);
    if nL == 0
        return;
    end

    %% Paraules de cada línia: el centre vertical dins de la caixa

    caixesL = reshape([linies.caixa], 4, [])';
    if ~isempty(paraules)
        yc = (caixes(:, 2) + caixes(:, 4)) / 2;
        for p = 1:numel(paraules)
            dins = find(yc(p) >= caixesL(:, 2) & yc(p) <= caixesL(:, 4));
            if isempty(dins)
                continue;
            end
            % Si n'hi ha més d'una, la de centre més proper.
            [~, k] = min(abs((caixesL(dins, 2) + caixesL(dins, 4)) / 2 - yc(p)));
            liniaParaula(p) = dins(k);
        end
    end
    confiances = ones(numel(paraules), 1);
    if isfield(res, 'text') && numel(res.text.confiances) == numel(paraules)
        confiances = res.text.confiances;
    end

    alcadaMediana = median(caixesL(:, 4) - caixesL(:, 2));

    for i = 1:nL
        c = caixesL(i, :);
        ample = max(c(3) - c(1), 1);
        alt = max(c(4) - c(2), 1);

        %% Geometria de la caixa (P14)
        blocs = linies(i).blocs;
        if size(blocs, 1) > 1
            buits = blocs(2:end, 1) - blocs(1:end-1, 3);
            buitMax = max(buits) / Wt;
        else
            buitMax = 0;
        end
        geom = [(c(2) + c(4)) / 2 / Ht, i / nL, c(1) / Wt, c(3) / Wt, ...
            ample / Wt, alt / alcadaMediana, ample / alt, ...
            linies(i).tinta / (ample * alt), size(blocs, 1), buitMax, ...
            (blocs(end, 3) - blocs(end, 1)) / Wt];

        %% Text llegit dins de la línia
        idx = find(liniaParaula == i);
        if isempty(idx)
            text = '';
            trets = zeros(1, 10);
        else
            [~, perX] = sort(caixes(idx, 1));
            idx = idx(perX);
            text = strjoin(paraules(idx)', ' ');
            [~, t] = extreu_dades(paraules(idx), caixes(idx, :), opcExtraccio);
            senseEspais = regexprep(text, '\s', '');
            nCar = max(numel(senseEspais), 1);
            trets = [numel(idx), mean(confiances(idx)), ...
                sum(isstrprop(senseEspais, 'digit')) / nCar, ...
                sum(isstrprop(senseEspais, 'upper')) / nCar, ...
                any([t.tePreu]), any([t.clauTotal]), any([t.clauSubtotal]), ...
                any([t.exclosa]), any([t.meta]), any([t.adreca])];
        end
        textLinies{i} = text;

        %% Estadístiques de gris del fragment (proposta del 30/11)
        x0 = max(1, floor(c(1)) + 1);  x1 = min(Wt, ceil(c(3)));
        y0 = max(1, floor(c(2)) + 1);  y1 = min(Ht, ceil(c(4)));
        g = res.tiquet(y0:y1, x0:x1);
        gris = [min(g(:)), max(g(:)), mean(g(:)), std(g(:))];

        %% HOG de la línia (P16)
        retall = imresize(res.textClar(y0:y1, x0:x1), midaHOG);
        hog = extractHOGFeatures(retall, 'CellSize', celaHOG);

        X(i, :) = [geom, gris, trets, double(hog(:))'];
    end
end
