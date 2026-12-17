function resum = subratlla_dades(carpetaEntrada, carpetaSortida, desarRetalls)
%SUBRATLLA_DADES  Ressalta els camps anotats (total, data, empresa, adreça).
%   resum = subratlla_dades(carpetaEntrada, carpetaSortida, desarRetalls)

    if nargin < 3
        desarRetalls = false;
    end

    % Ordre de prioritat: si una zona coincideix amb més d'un camp, es
    % queda amb el primer.
    camps  = {'total', 'date', 'company', 'address'};
    noms   = {'Total', 'Data', 'Empresa', 'Adreça'};
    colors = [0.84 0.15 0.16; 0.12 0.47 0.71; 0.17 0.63 0.17; 1.00 0.50 0.05];
    extensions = {'.jpg', '.jpeg', '.png', '.bmp', '.tif', '.tiff'};

    if ~isfolder(carpetaSortida)
        mkdir(carpetaSortida);
    end
    dirRetalls = fullfile(carpetaSortida, 'retalls');
    if desarRetalls && ~isfolder(dirRetalls)
        mkdir(dirRetalls);
    end

    fitxers = dir(fullfile(carpetaEntrada, '*'));
    fitxers = fitxers(~[fitxers.isdir]);
    [~, ~, ext] = cellfun(@fileparts, {fitxers.name}, 'UniformOutput', false);
    fitxers = fitxers(ismember(lower(ext), extensions));

    filesCSV = cell(0, 8);
    resum = struct('imatge', {}, 'total', {}, 'date', {}, ...
        'company', {}, 'address', {});
    nSenseJSON = 0;

    for k = 1:numel(fitxers)

        nomFitxer = fitxers(k).name;
        [~, nom] = fileparts(nomFitxer);
        rutaJSON = fullfile(carpetaEntrada, [nom '.json']);

        if ~isfile(rutaJSON)
            nSenseJSON = nSenseJSON + 1;
            continue;
        end

        try
            [paraules, caixes, entitats] = llegeix_anotacio(rutaJSON);
            im = imread(fullfile(carpetaEntrada, nomFitxer));
        catch ME
            fprintf('  %s: no s''ha pogut llegir (%s)\n', nomFitxer, ME.message);
            continue;
        end

        % Zones que corresponen a cada camp.
        campZona = zeros(numel(paraules), 1);   % 0 = cap camp
        for i = 1:numel(paraules)
            if ~caixaValida(caixes(i, :))
                continue;
            end
            for c = 1:numel(camps)
                if coincideix(camps{c}, paraules{i}, valorCamp(entitats, camps{c}))
                    campZona(i) = c;
                    break;
                end
            end
        end

        comptes = arrayfun(@(c) sum(campZona == c), 1:numel(camps));
        dibuixa(im, caixes, campZona, comptes, colors, noms, ...
            sprintf('%s · total anotat: %s', nom, valorCamp(entitats, 'total')), ...
            fullfile(carpetaSortida, [nom '_subratllat.png']));

        % Taula de zones i retalls.
        for i = find(campZona)'
            camp = camps{campZona(i)};
            c = caixes(i, :);
            filesCSV(end+1, :) = {nomFitxer, camp, valorCamp(entitats, camp), ...
                paraules{i}, c(1), c(2), c(3), c(4)}; %#ok<AGROW>

            if desarRetalls
                retall = retallaZona(im, c);
                imwrite(retall, fullfile(dirRetalls, ...
                    sprintf('%s_%s_%03d.png', nom, camp, i - 1)));
            end
        end

        resum(end+1) = struct('imatge', nomFitxer, 'total', comptes(1), ...
            'date', comptes(2), 'company', comptes(3), 'address', comptes(4)); %#ok<AGROW>

        perduts = {};
        for c = 1:numel(camps)
            if ~isempty(valorCamp(entitats, camps{c})) && comptes(c) == 0
                perduts{end+1} = noms{c}; %#ok<AGROW>
            end
        end
        if isempty(perduts)
            fprintf('  %s: total x%d\n', nomFitxer, comptes(1));
        else
            fprintf('  %s: total x%d · sense zona: %s\n', nomFitxer, ...
                comptes(1), strjoin(perduts, ', '));
        end
    end

    taula = cell2table(filesCSV, 'VariableNames', {'imatge', 'camp', ...
        'valor_anotat', 'text_zona', 'x0', 'y0', 'x1', 'y1'});
    writetable(taula, fullfile(carpetaSortida, 'camps_detectats.csv'));

    fprintf('\nImatges: %d · amb anotacions: %d · sense JSON (omeses): %d\n', ...
        numel(fitxers), numel(resum), nSenseJSON);
    for c = 1:numel(camps)
        if isempty(resum)
            break;
        end
        n = [resum.(camps{c})];
        fprintf('  %-8s trobat a %d/%d tiquets (%d amb més d''una zona)\n', ...
            noms{c}, sum(n > 0), numel(n), sum(n > 1));
    end
end


%% ------------------------------------------------------------------------
%% Funcions auxiliars

function valor = valorCamp(entitats, camp)
    valor = '';
    if isfield(entitats, camp) && ~isempty(entitats.(camp))
        valor = char(entitats.(camp));
    end
end

function tf = caixaValida(c)
    tf = numel(c) == 4 && all(isfinite(c)) && c(3) > c(1) && c(4) > c(2);
end

function t = normalitzaText(t)
    % Majúscules, només lletres i xifres, un espai entre paraules.
    t = strtrim(regexprep(upper(t), '[^0-9A-Z]+', ' '));
end

function t = normalitzaValor(t)
    % Per a imports i dates: sense espais, conservant . , / -
    t = regexprep(upper(t), '\s+', '');
end

function tf = coincideix(camp, zona, valor)
    tf = false;
    if isempty(valor)
        return;
    end

    switch camp
        case 'total'
            % L'import ha d'aparèixer sencer: "RM60.30" sí, "160.30" no.
            patro = ['(?<![\d.,])' regexptranslate('escape', normalitzaValor(valor)) '(?!\d)'];
            tf = ~isempty(regexp(normalitzaValor(zona), patro, 'once'));

        case 'date'
            tf = contains(normalitzaValor(zona), normalitzaValor(valor));

        otherwise
            % Empresa i adreça: la zona ha de ser un tros sencer del valor.
            % Les zones curtes (p. ex. "27") només compten si són tot el valor.
            zn = normalitzaText(zona);
            vn = normalitzaText(valor);
            if isempty(zn)
                return;
            end
            tf = strcmp(zn, vn) || ...
                (numel(zn) >= 5 && contains([' ' vn ' '], [' ' zn ' ']));
    end
end

function retall = retallaZona(im, c)
    % Les coordenades són píxels amb origen 0 (com PIL): la columna x0
    % correspon a la x0+1 de MATLAB i x1 és exclusiu.
    [H, W, ~] = size(im);
    files    = max(1, c(2) + 1):min(H, c(4));
    columnes = max(1, c(1) + 1):min(W, c(3));
    retall = im(files, columnes, :);
end

function dibuixa(im, caixes, campZona, comptes, colors, noms, titol, ruta)
    [H, W, ~] = size(im);
    f = figure('Visible', 'off', 'Position', [100 100 600 round(600 * H / W)]);
    imshow(im);
    hold on;

    % Origen 0 de les anotacions -> vores de píxel de MATLAB (+0.5).
    for i = 1:size(caixes, 1)
        if ~caixaValida(caixes(i, :))
            continue;
        end
        x = caixes(i, [1 3 3 1]) + 0.5;
        y = caixes(i, [2 2 4 4]) + 0.5;

        if campZona(i) == 0
            patch(x, y, 'w', 'FaceColor', 'none', ...
                'EdgeColor', [0.6 0.6 0.6], 'LineWidth', 0.5);
        else
            color = colors(campZona(i), :);
            patch(x, y, color, 'FaceAlpha', 0.3, ...
                'EdgeColor', color, 'LineWidth', 1.5);
        end
    end

    % Llegenda amb el nombre de zones de cada camp.
    h = gobjects(1, numel(noms));
    for c = 1:numel(noms)
        h(c) = patch(NaN, NaN, colors(c, :), 'FaceAlpha', 0.5, 'EdgeColor', 'none');
    end
    etiquetes = arrayfun(@(c) sprintf('%s (%d)', noms{c}, comptes(c)), ...
        1:numel(noms), 'UniformOutput', false);
    legend(h, etiquetes, 'Location', 'northeast', 'FontSize', 8);

    title(titol, 'Interpreter', 'none');
    hold off;

    saveas(f, ruta);
    close(f);
end
