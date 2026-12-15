%% PIPELINE  Controlador: preprocessament, extracció i subratllat de tots
% els tiquets d'una carpeta. Explicació completa a README.md.

clear; close all; clc;

%% 0. Configuració

cfg.carpetaEntrada = 'Dataset';        % carpeta amb les imatges
cfg.carpetaSortida = 'resultats';

cfg.executarPreprocessament = true;    % necessari per a l'extracció
cfg.executarExtraccio       = true;
cfg.executarSubratllat      = true;
cfg.desarFigures            = false;    % una figura resum per imatge
cfg.desarRetalls            = false;   % retall de cada zona subratllada

% D'on surt el text per a l'extracció:
%   'ocr'        el text llegit amb OCR al tiquet preprocessat
%   'anotacions' la transcripció del JSON, si n'hi ha (serveix per avaluar
%                les regles d'extracció sense els errors de l'OCR)
cfg.fontText     = 'ocr';
cfg.incloureText = false;              % afegeix el text llegit a l'informe

% Classificador de línies (capçalera, article, total, altres). Es crea amb
% entrena_classificador.m. Si no existeix, l'extracció fa servir les regles.
cfg.usarClassificador   = true;
cfg.fitxerClassificador = 'classificador.mat';

% Descàrrega d'exemples de SROIE (imatge + JSON) a carpetaEntrada.
% 0 = no descarregar. Cal connexió i la llibreria datasets a l'entorn.
% Per treballar amb SROIE: cfg.carpetaEntrada = 'dataset_anotat' i
% cfg.exemplesSROIE = 20 (només la primera vegada).
cfg.exemplesSROIE = 0;
cfg.splitSROIE    = 'train';

% Python de l'entorn virtual del projecte (només per a la descàrrega).
if ispc
    cfg.python = fullfile('.venv', 'Scripts', 'python.exe');
else
    cfg.python = fullfile('.venv', 'bin', 'python');
end
cfg.scriptDescarrega = 'descarrega_sroie.py';

% Paràmetres. Els camps que no s'indiquin prenen el valor per defecte de
% preprocessa_tiquet.m i extreu_dades.m.
cfg.opcions = struct();
% cfg.opcions.corregeixPerspectiva = true;
% cfg.opcions.comprova180          = true;
% cfg.opcions.idiomaOCR            = 'spanish';
cfg.opcionsExtraccio = struct();
cfg.opcionsLinies    = struct();

extensions = {'.jpg', '.jpeg', '.png', '.bmp', '.tif', '.tiff'};

%% 1. Descàrrega opcional d'exemples anotats

if cfg.exemplesSROIE > 0
    if ~isfile(cfg.python)
        warning('No es troba %s. S''utilitzarà "python" del sistema.', cfg.python);
        cfg.python = 'python';
    end
    ordre = sprintf('"%s" "%s" --n %d --split %s --sortida "%s"', ...
        cfg.python, cfg.scriptDescarrega, cfg.exemplesSROIE, ...
        cfg.splitSROIE, cfg.carpetaEntrada);
    executaOrdre(ordre, 'descàrrega de SROIE');
end

%% 2. Preparació de carpetes

if ~isfolder(cfg.carpetaEntrada)
    error('No existeix la carpeta d''entrada: %s', cfg.carpetaEntrada);
end

dirPre = fullfile(cfg.carpetaSortida, 'preprocessament');
dirSub = fullfile(cfg.carpetaSortida, 'subratllat');
creaCarpeta(cfg.carpetaSortida);
creaCarpeta(dirPre);
creaCarpeta(dirSub);

%% 3. Llista d'imatges

% Filtrem per extensió en minúscules per no duplicar fitxers a Windows,
% on dir('*.jpg') i dir('*.JPG') retornen els mateixos fitxers.
fitxers = dir(fullfile(cfg.carpetaEntrada, '*'));
fitxers = fitxers(~[fitxers.isdir]);
[~, ~, ext] = cellfun(@fileparts, {fitxers.name}, 'UniformOutput', false);
fitxers = fitxers(ismember(lower(ext), extensions));

nImatges = numel(fitxers);
fprintf('S''han trobat %d imatges a %s\n', nImatges, cfg.carpetaEntrada);

if nImatges == 0
    return;
end

%% 4. Preprocessament i extracció de cada imatge

if cfg.executarPreprocessament

    resum = repmat(struct('imatge', '', 'estat', '', 'gir', NaN, ...
        'perspectiva', false, 'capgirat', false, 'senseFons', false, ...
        'fraccioPaper', NaN, 'nLinies', 0, 'nAvisos', 0, ...
        'avisos', '', 'error', '', 'segons', NaN), nImatges, 1);

    % Classificador entrenat (model kNN, característiques triades, mu, sigma).
    classificador = [];
    if cfg.usarClassificador
        if isfile(cfg.fitxerClassificador)
            classificador = load(cfg.fitxerClassificador);
            fprintf('Classificador de línies: %s\n', cfg.fitxerClassificador);
        else
            fprintf(['No hi ha %s: l''extracció fa servir les regles ' ...
                '(executa entrena_classificador.m per crear-lo).\n'], ...
                cfg.fitxerClassificador);
        end
    end

    fitxes = cell(nImatges, 1);            % text de l'informe per imatge
    filesDades = cell(0, 13);              % resum_dades.csv
    filesArticles = cell(0, 3);            % articles.csv

    for k = 1:nImatges

        nomFitxer = fitxers(k).name;
        [~, nom] = fileparts(nomFitxer);
        resum(k).imatge = nomFitxer;
        fprintf('[%d/%d] %s ... ', k, nImatges, nomFitxer);
        tInici = tic;

        try
            im = imread(fullfile(cfg.carpetaEntrada, nomFitxer));
            res = preprocessa_tiquet(im, cfg.opcions);

            % Imatges intermèdies.
            imwrite(res.mascara,    fullfile(dirPre, [nom '_mascara.png']));
            imwrite(res.tiquet,     fullfile(dirPre, [nom '_tiquet.png']));
            imwrite(res.textGlobal, fullfile(dirPre, [nom '_otsu.png']));
            imwrite(res.textBlocs,  fullfile(dirPre, [nom '_blocs.png']));

            % Paràmetres de les transformacions (gir, perspectiva, 180°).
            desaJSON(res.info, fullfile(dirPre, [nom '_info.json']));

            if cfg.desarFigures
                desaFigura(im, res, fullfile(dirPre, [nom '_resum.png']));
            end

            resum(k).estat        = 'ok';
            resum(k).gir          = res.info.gir;
            resum(k).perspectiva  = res.info.perspectiva;
            resum(k).capgirat     = res.info.capgirat;
            resum(k).senseFons    = res.info.senseFons;
            resum(k).fraccioPaper = res.info.fraccioPaper;
            resum(k).nAvisos      = numel(res.info.avisos);
            resum(k).avisos       = strjoin(res.info.avisos, ' | ');

            % Línies de text per morfologia.
            linies = detecta_linies(res, cfg.opcionsLinies);
            resum(k).nLinies = numel(linies);

            % Extracció de dades.
            if cfg.executarExtraccio
                rutaJSON = fullfile(cfg.carpetaEntrada, [nom '.json']);
                teAnotacio = isfile(rutaJSON);
                entitats = struct();

                if teAnotacio
                    [parAnot, caixesAnot, entitats] = llegeix_anotacio(rutaJSON);
                end

                if strcmp(cfg.fontText, 'anotacions') && teAnotacio
                    % Les caixes del JSON són de la imatge original: les
                    % portem al tiquet alineat.
                    paraules = parAnot;
                    caixes = porta_caixes(caixesAnot, res.tform);
                    font = 'anotació del JSON';
                else
                    paraules = res.text.paraules;
                    caixes = res.text.caixes;
                    font = 'OCR';
                    if ~res.text.disponible
                        font = 'OCR (no disponible)';
                    end
                end

                % Classe de cada línia i, per tant, de cada paraula.
                opcExtr = cfg.opcionsExtraccio;
                classesLinies = repmat({''}, numel(linies), 1);
                if ~isempty(classificador) && ~isempty(linies)
                    [X, ~, ~, liniaParaula] = descriptors_linies(linies, res, ...
                        paraules, caixes, opcExtr);
                    classesLinies = classifica_linies(classificador, X);
                    opcExtr.classes = repmat({''}, numel(paraules), 1);
                    teLinia = liniaParaula > 0;
                    opcExtr.classes(teLinia) = classesLinies(liniaParaula(teLinia));
                    font = [font ' + classificador'];
                end
                imwrite(dibuixaLinies(res.tiquet, linies, classesLinies), ...
                    fullfile(dirPre, [nom '_linies.png']));

                dades = extreu_dades(paraules, caixes, opcExtr);
                aval = avalua(dades, entitats, teAnotacio);
                fitxes{k} = fitxa(nomFitxer, font, dades, aval, res.info, ...
                    cfg.incloureText);

                filesDades(end+1, :) = filaDades(nomFitxer, font, dades, aval); %#ok<SAGROW>
                for a = 1:numel(dades.articles)
                    filesArticles(end+1, :) = {nomFitxer, ...
                        dades.articles(a).descripcio, dades.articles(a).preu}; %#ok<SAGROW>
                end
            end

            fprintf('ok');
            if resum(k).nAvisos > 0
                fprintf(' (%d avisos)', resum(k).nAvisos);
            end
            fprintf('\n');

        catch ME
            resum(k).estat = 'error';
            resum(k).error = ME.message;
            fitxes{k} = sprintf('%s\n%s\nERROR: %s\n\n', repmat('=', 1, 70), ...
                nomFitxer, ME.message);
            fprintf('ERROR: %s\n', ME.message);
        end

        resum(k).segons = toc(tInici);
    end

    writetable(struct2table(resum), ...
        fullfile(cfg.carpetaSortida, 'resum_preprocessament.csv'));

    nOk = sum(strcmp({resum.estat}, 'ok'));
    fprintf(['\nPreprocessament: %d correctes, %d amb error, %d amb avisos, ' ...
        '%d amb perspectiva corregida, %d girats 180°.\n'], nOk, nImatges - nOk, ...
        sum([resum.nAvisos] > 0), sum([resum.perspectiva]), sum([resum.capgirat]));

    if cfg.executarExtraccio
        desaInformeDades(cfg, fitxes, filesDades, filesArticles);
    end
end

%% 5. Subratllat de les dades anotades

if cfg.executarSubratllat
    fprintf('\nSubratllat de les dades anotades:\n');
    subratlla_dades(cfg.carpetaEntrada, dirSub, cfg.desarRetalls);
end

fprintf('\nResultats desats a %s\n', cfg.carpetaSortida);


%% ------------------------------------------------------------------------
%% Funcions locals: fitxers i figures

function creaCarpeta(carpeta)
    if ~isfolder(carpeta)
        mkdir(carpeta);
    end
end

function executaOrdre(ordre, descripcio)
    fprintf('\nExecutant %s:\n  %s\n', descripcio, ordre);
    [estat, sortida] = system(ordre);
    fprintf('%s\n', sortida);
    if estat ~= 0
        warning('La %s ha acabat amb codi %d.', descripcio, estat);
    end
end

function desaJSON(dades, ruta)
    fid = fopen(ruta, 'w', 'n', 'UTF-8');
    if fid < 0
        warning('No s''ha pogut escriure %s', ruta);
        return;
    end
    fprintf(fid, '%s', jsonencode(dades));
    fclose(fid);
end

function desaFigura(im, res, ruta)
    f = figure('Visible', 'off', 'Position', [100 100 1500 500]);

    correccions = sprintf('Gir %.1f°', res.info.gir);
    if res.info.perspectiva
        correccions = [correccions ' · perspectiva'];
    end
    if res.info.capgirat
        correccions = [correccions ' · 180°'];
    end

    subplot(1,5,1); imshow(im);             title('Original');
    subplot(1,5,2); imshow(res.mascara);    title('Màscara del paper');
    subplot(1,5,3); imshow(res.tiquet);     title(correccions);
    subplot(1,5,4); imshow(res.textGlobal); title('Otsu global');
    subplot(1,5,5); imshow(res.textBlocs);
    title(sprintf('Blocs: %d - %.2f', res.info.midaBloc, res.info.diferencia));

    if ~isempty(res.info.avisos)
        sgtitle(strjoin(res.info.avisos, ' | '), 'Color', [0.8 0 0], ...
            'FontSize', 9);
    end

    saveas(f, ruta);
    close(f);
end


function rgb = dibuixaLinies(tiquet, linies, classes)
    % Caixa de cada línia amb el color de la seva classe.
    colors = struct('capcalera', [0 0.6 0], 'article', [0 0.3 1], ...
        'total', [0.9 0 0], 'altres', [0.6 0.6 0.6]);
    rgb = repmat(tiquet, [1 1 3]);
    [Ht, Wt] = size(tiquet);
    for i = 1:numel(linies)
        c = round(linies(i).caixa);
        x0 = max(1, c(1)); x1 = min(Wt, c(3));
        y0 = max(1, c(2)); y1 = min(Ht, c(4));
        color = [1 0.5 0];                          % sense classificar
        if ~isempty(classes{i}) && isfield(colors, classes{i})
            color = colors.(classes{i});
        end
        for canal = 1:3
            rgb(y0:y1, [x0 x1], canal) = color(canal);
            rgb([y0 y1], x0:x1, canal) = color(canal);
        end
    end
end


%% ------------------------------------------------------------------------
%% Funcions locals: avaluació i informe de dades

function a = avalua(dades, entitats, teAnotacio)
    % Compara el local i el total trobats amb l'anotació, si n'hi ha.
    a = struct('teAnotacio', teAnotacio, 'totalAnotat', '', ...
        'totalCorrecte', NaN, 'empresaAnotada', '', 'localCorrecte', NaN);
    if ~teAnotacio
        return;
    end

    if isfield(entitats, 'total') && ~isempty(entitats.total)
        a.totalAnotat = char(entitats.total);
        valor = str2double(regexprep(a.totalAnotat, '[^\d.\-]', ''));
        a.totalCorrecte = double(~isnan(dades.total) && ~isnan(valor) && ...
            abs(valor - dades.total) < 0.005);
    end

    if isfield(entitats, 'company') && ~isempty(entitats.company)
        a.empresaAnotada = char(entitats.company);
        a.localCorrecte = double(coincideixNom(dades.local, a.empresaAnotada));
    end
end

function tf = coincideixNom(trobat, anotat)
    % Igual o un conté l'altre, després de normalitzar.
    t = strtrim(regexprep(upper(trobat), '[^0-9A-Z]+', ' '));
    n = strtrim(regexprep(upper(anotat), '[^0-9A-Z]+', ' '));
    tf = ~isempty(t) && (strcmp(t, n) || ...
        (numel(t) >= 5 && contains(n, t)) || (numel(n) >= 5 && contains(t, n)));
end

function s = fitxa(nomFitxer, font, dades, aval, info, incloureText)
    % Text de l'informe per a un tiquet.
    linia = repmat('-', 1, 70);
    s = sprintf('%s\n%s\n%s\n', repmat('=', 1, 70), nomFitxer, linia);
    s = [s sprintf('Text llegit amb: %s\n\n', font)];

    % Local.
    if isempty(dades.local)
        s = [s sprintf('Local:   no trobat\n')];
    else
        s = [s sprintf('Local:   %s\n', dades.local)];
    end

    % Articles.
    n = numel(dades.articles);
    s = [s sprintf('\nArticles (%d):\n', n)];
    if n == 0
        s = [s sprintf('   cap article trobat\n')];
    end
    for a = 1:n
        desc = dades.articles(a).descripcio;
        if numel(desc) > 48
            desc = [desc(1:45) '...'];
        end
        s = [s sprintf('   %-48s %10.2f\n', desc, dades.articles(a).preu)]; %#ok<AGROW>
    end
    if n > 0
        s = [s sprintf('   %-48s %10.2f\n', 'Suma dels articles', dades.sumaArticles)];
    end

    % Total.
    if isnan(dades.total)
        s = [s sprintf('\nTotal:   no trobat\n')];
    else
        s = [s sprintf('\nTotal:   %.2f  (confiança %s; línia "%s")\n', ...
            dades.total, dades.confiancaTotal, dades.linies{dades.iTotal})];
    end
    if ~isnan(dades.subtotal)
        s = [s sprintf('Subtotal: %.2f\n', dades.subtotal)];
    end

    % Relació.
    s = [s sprintf('\nRelació: %s\n', dades.relacio)];

    % Correccions de la imatge.
    correccions = sprintf('gir %.1f°', info.gir);
    if info.perspectiva
        correccions = [correccions ', perspectiva corregida'];
    end
    if info.capgirat
        correccions = [correccions ', girat 180°'];
    end
    s = [s sprintf('Imatge:  %s\n', correccions)];

    % Comparació amb l'anotació.
    if aval.teAnotacio
        s = [s sprintf('\nAnotació: local "%s" (%s); total %s (%s)\n', ...
            aval.empresaAnotada, textEncert(aval.localCorrecte), ...
            aval.totalAnotat, textEncert(aval.totalCorrecte))];
    end

    if ~isempty(info.avisos)
        s = [s sprintf('Avisos:  %s\n', strjoin(info.avisos, ' | '))];
    end

    if incloureText && ~isempty(dades.linies)
        s = [s sprintf('\nText llegit:\n')];
        for i = 1:numel(dades.linies)
            classe = '';
            if ~isempty(dades.classesLinies{i})
                classe = sprintf('[%s] ', dades.classesLinies{i});
            end
            s = [s sprintf('   %s%s\n', classe, dades.linies{i})]; %#ok<AGROW>
        end
    end

    s = [s newline];
end

function t = textEncert(valor)
    if isnan(valor)
        t = 'sense anotació';
    elseif valor
        t = 'correcte';
    else
        t = 'incorrecte';
    end
end

function fila = filaDades(nomFitxer, font, dades, aval)
    n = numel(dades.articles);
    % 'total', 'subtotal' o 'no' (buit si no hi ha articles o total).
    coincideix = '';
    if ~isnan(dades.total) && n > 0
        if abs(dades.sumaArticles - dades.total) <= 0.02
            coincideix = 'total';
        elseif ~isnan(dades.subtotal) && abs(dades.sumaArticles - dades.subtotal) <= 0.02
            coincideix = 'subtotal';
        else
            coincideix = 'no';
        end
    end
    fila = {nomFitxer, font, dades.local, n, dades.sumaArticles, dades.total, ...
        dades.confiancaTotal, dades.subtotal, coincideix, aval.totalAnotat, ...
        aval.totalCorrecte, aval.empresaAnotada, aval.localCorrecte};
end

function desaInformeDades(cfg, fitxes, filesDades, filesArticles)
    if isempty(filesDades)
        fprintf('\nExtracció: no s''ha pogut processar cap tiquet.\n');
        return;
    end

    noms ={'imatge', 'font_text', 'local', 'n_articles', 'suma_articles', ...
        'total', 'confianca_total', 'subtotal', 'suma_coincideix', ...
        'total_anotat', 'total_correcte', 'empresa_anotada', 'local_correcte'};
    taula = cell2table(filesDades, 'VariableNames', noms);
    writetable(taula, fullfile(cfg.carpetaSortida, 'resum_dades.csv'));

    articles = cell2table(filesArticles, 'VariableNames', ...
        {'imatge', 'descripcio', 'preu'});
    writetable(articles, fullfile(cfg.carpetaSortida, 'articles.csv'));

    % Resum global al principi de l'informe.
    n = height(taula);
    ambLocal  = sum(~cellfun(@isempty, taula.local));
    ambTotal  = sum(~isnan(taula.total));
    ambArts   = sum(taula.n_articles > 0);
    coincid   = sum(strcmp(taula.suma_coincideix, 'total'));
    coincSub  = sum(strcmp(taula.suma_coincideix, 'subtotal'));
    totalAlta = sum(strcmp(taula.confianca_total, 'alta'));
    anotTotal = ~isnan(taula.total_correcte);
    anotLocal = ~isnan(taula.local_correcte);

    cap = sprintf('INFORME DE DADES EXTRETES DELS TIQUETS\n');
    cap = [cap sprintf('Data: %s\n', datestr(now, 'dd/mm/yyyy HH:MM'))]; %#ok<TNOW1,DATST>
    cap = [cap sprintf('Carpeta: %s\n', cfg.carpetaEntrada)];
    cap = [cap sprintf('Font del text: %s\n\n', cfg.fontText)];
    cap = [cap sprintf('Tiquets processats:             %d\n', n)];
    cap = [cap sprintf('Amb nom del local:              %d\n', ambLocal)];
    cap = [cap sprintf('Amb total:                      %d\n', ambTotal)];
    cap = [cap sprintf('Amb algun article:              %d\n', ambArts)];
    cap = [cap sprintf('  amb paraula clau (alta):      %d\n', totalAlta)];
    cap = [cap sprintf('Suma d''articles = total:        %d\n', coincid)];
    cap = [cap sprintf('Suma d''articles = subtotal:     %d\n', coincSub)];
    if any(anotTotal)
        cap = [cap sprintf('Total correcte (anotats):       %d de %d\n', ...
            sum(taula.total_correcte(anotTotal)), sum(anotTotal))];
    end
    if any(anotLocal)
        cap = [cap sprintf('Local correcte (anotats):       %d de %d\n', ...
            sum(taula.local_correcte(anotLocal)), sum(anotLocal))];
    end
    cap = [cap newline];

    ruta = fullfile(cfg.carpetaSortida, 'informe_dades.txt');
    fid = fopen(ruta, 'w', 'n', 'UTF-8');
    fprintf(fid, '%s', cap);
    for k = 1:numel(fitxes)
        if ~isempty(fitxes{k})
            fprintf(fid, '%s', fitxes{k});
        end
    end
    fclose(fid);

    fprintf('\nExtracció: %d amb local, %d amb total, %d amb articles. Informe a %s\n', ...
        ambLocal, ambTotal, ambArts, ruta);
end
