function linies = detecta_linies(res, opc)
%DETECTA_LINIES  Troba les línies de text del tiquet per morfologia.
%   linies = detecta_linies(res, opc). Cada línia té la caixa [x0 y0 x1 y1]
%   (origen 0, com l'OCR) i els blocs de text que conté.

    if nargin < 2
        opc = struct();
    end
    opc = completaOpcions(opc);

    % Text = 1 (la binarització d'Otsu del top-hat deixa el paper a 1).
    bw = ~res.textGlobal & res.mascaraTiquet;
    [Ht, Wt] = size(bw);

    %% 1. Neteja de soroll per àrea i alçada (P8/P11: etiquetatge)

    eti = bwlabel(bw, 8);
    Dades = regionprops(eti, 'Area', 'BoundingBox');
    if isempty(Dades)
        linies = liniesBuides();
        return;
    end
    caixes = reshape([Dades.BoundingBox], 4, [])';
    arees = [Dades.Area]';
    alcades = caixes(:, 4);

    % Lletres: ni punts de soroll ni taques grans (ombres, vores, logotips).
    valides = arees >= opc.areaMinima & alcades <= opc.alcadaMaxima * Ht;
    if ~any(valides)
        linies = liniesBuides();
        return;
    end
    bwNet = ismember(eti, find(valides));
    alcadaLletra = median(alcades(valides));

    %% 2. Blocs de text: tancament amb un rectangle horitzontal (P9/P10)

    % Uneix les lletres d'una paraula i les paraules properes, però no la
    % descripció amb el preu si hi ha molt espai entre ells.
    ee = strel('rectangle', [1, max(3, round(opc.factorBloc * alcadaLletra))]);
    blocs = imclose(bwNet, ee);
    etiBlocs = bwlabel(blocs, 8);

    %% 3. Línies: watershed sobre la projecció horitzontal (P4, P10, P12)

    % Tinta de cada fila, suavitzada amb un filtre gaussià (P4).
    perfil = sum(bwNet, 2);
    mediana = median(perfil(perfil > 0));
    perfilS = imfilter(perfil, fspecial('gaussian', [7 1], 1.5), 'replicate');

    % Cada línia de text és un màxim del perfil. Com a la P12 (separar
    % cèl·lules que es toquen), fem watershed sobre -perfil amb marcadors:
    % els H-màxims (P10) només marquen pics prou alts, i les valls entre
    % línies queden tallades encara que no arribin a zero.
    marques = imextendedmax(perfilS, opc.fraccioH * mediana);
    marques = marques & perfilS > opc.fraccioPerfil * mediana;
    segm = watershed(imimposemin(-perfilS, marques));

    filesText = perfil > opc.fraccioPerfil * mediana;
    nBandes = max(segm(:));

    %% 4. Caixes i blocs de cada línia

    linies = liniesBuides();
    for b = 1:nBandes
        fila = find(segm == b & filesText);
        if isempty(fila)
            continue;
        end
        y0 = min(fila);  y1 = max(fila);
        if y1 - y0 + 1 < opc.alcadaMinima * alcadaLletra
            continue;   % ratlles separadores i soroll
        end
        tinta = bwNet(y0:y1, :);
        [~, col] = find(tinta);
        if numel(col) < opc.tintaMinima
            continue;
        end
        x0 = min(col);  x1 = max(col);

        % Blocs que hi ha dins de la banda, ordenats d'esquerra a dreta.
        idBlocs = unique(etiBlocs(y0:y1, :));
        idBlocs = idBlocs(idBlocs > 0);
        caixesBlocs = zeros(numel(idBlocs), 4);
        for k = 1:numel(idBlocs)
            [fb, cb] = find(etiBlocs(y0:y1, :) == idBlocs(k));
            caixesBlocs(k, :) = [min(cb) - 1, y0 + min(fb) - 2, ...
                                 max(cb), y0 + max(fb) - 1];
        end
        [~, ordre] = sort(caixesBlocs(:, 1));

        n = numel(linies) + 1;
        linies(n).caixa  = [x0 - 1, y0 - 1, x1, y1];      % origen 0
        linies(n).blocs  = caixesBlocs(ordre, :);
        linies(n).tinta  = nnz(tinta(:, x0:x1));
        linies(n).alcadaLletra = alcadaLletra;
    end
end


function linies = liniesBuides()
    linies = struct('caixa', {}, 'blocs', {}, 'tinta', {}, 'alcadaLletra', {});
end

function opc = completaOpcions(opc)
    d.areaMinima   = 6;     % px: per sota és soroll
    d.alcadaMaxima = 0.15;  % fracció de l'alçada del tiquet
    d.factorBloc   = 1.2;   % amplada del rectangle / alçada de lletra
    d.tintaMinima  = 20;    % px de text perquè una banda sigui línia
    d.fraccioPerfil = 0.15; % tinta mínima d'una fila / mediana de les files
    d.fraccioH     = 0.3;   % alçada mínima d'un pic (H-màxims) / mediana
    d.alcadaMinima = 0.4;   % alçada mínima d'una línia / alçada de lletra
    camps = fieldnames(d);
    for i = 1:numel(camps)
        if ~isfield(opc, camps{i})
            opc.(camps{i}) = d.(camps{i});
        end
    end
end
