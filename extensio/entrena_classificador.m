%% ENTRENA_CLASSIFICADOR  Classificador de línies de text (P14, P16).
% Cada línia detectada per morfologia és una mostra: descriptors
% geomètrics, de text i HOG + l'etiqueta que surt de l'anotació SROIE.
% Desa el model a classificador.mat, que pipeline.m fa servir.

clear; close all;

% Carpeta d'aquest script (on es desen les dades i el model).
dirExtensio = fileparts(mfilename('fullpath'));

%% 0. Configuració

carpeta  = fullfile(dirExtensio, 'dataset_anotat');   % imatges + JSON de SROIE
fontText = 'ocr';                 % 'ocr' (com a pipeline) o 'anotacions'
nCaracteristiques = 20;           % les més significatives segons MRMR
K = 5;                            % veïns del kNN
nPlecs = 5;                       % validació creuada per imatges
fitxerSortida = fullfile(dirExtensio, 'classificador.mat');

opcions = struct();               % opcions de preprocessa_tiquet
opcionsOCR = struct();            % opcions de llegeix_text

%% 1. Patrons: característiques + etiqueta (com a la P16)

fitxers = dir(fullfile(carpeta, '*.json'));
if isempty(fitxers)
    error('No hi ha JSON a %s. Descarrega SROIE amb descarrega_sroie.py.', carpeta);
end

patrons = [];
etiquetes = {};
imatgeMostra = [];
noms = {};

for k = 1:numel(fitxers)
    [~, nom] = fileparts(fitxers(k).name);
    rutaImatge = '';
    for ext = {'.jpg', '.png', '.jpeg'}
        if isfile(fullfile(carpeta, [nom ext{1}]))
            rutaImatge = fullfile(carpeta, [nom ext{1}]);
        end
    end
    if isempty(rutaImatge)
        continue;
    end
    fprintf('[%d/%d] %s\n', k, numel(fitxers), nom);

    [parAnot, caixesAnot, entitats] = llegeix_anotacio(fullfile(carpeta, fitxers(k).name));
    im = imread(rutaImatge);
    res = preprocessa_tiquet(im, opcions);
    if strcmp(fontText, 'ocr')
        res = llegeix_text(res, im, opcionsOCR, opcions);
    end
    linies = detecta_linies(res);
    if isempty(linies)
        continue;
    end

    % Anotació portada al tiquet alineat (transformPointsForward, P19)
    caixesAnotT = porta_caixes(caixesAnot, res.tform);

    if strcmp(fontText, 'anotacions')
        paraules = parAnot;
        caixes = caixesAnotT;
    else
        paraules = res.text.paraules;
        caixes = res.text.caixes;
    end

    [X, noms] = descriptors_linies(linies, res, paraules, caixes);
    eti = etiqueta_linies(linies, parAnot, caixesAnotT, entitats);

    valides = ~cellfun(@isempty, eti);
    patrons = [patrons; X(valides, :)]; %#ok<AGROW>
    etiquetes = [etiquetes; eti(valides)]; %#ok<AGROW>
    imatgeMostra = [imatgeMostra; k * ones(nnz(valides), 1)]; %#ok<AGROW>
end

classes = categorical(etiquetes);
fprintf('\n%d línies de %d imatges\n', numel(classes), numel(unique(imatgeMostra)));
disp(countcats(classes)');
disp(categories(classes)');
save(fullfile(dirExtensio, 'patrons_linies.mat'), 'patrons', 'etiquetes', ...
    'imatgeMostra', 'noms');

%% 2. Anàlisi de significància (MRMR, P16)

[idx_mrmr, score_mrmr] = fscmrmr(patrons, classes);
nMostrar = min(30, numel(idx_mrmr));
figure, bar(score_mrmr(idx_mrmr(1:nMostrar))), title('MRMR significance')
xticks(1:nMostrar), xticklabels(noms(idx_mrmr(1:nMostrar))), xtickangle(60)

sel = idx_mrmr(1:min(nCaracteristiques, numel(idx_mrmr)));
fprintf('\nCaracterístiques triades:\n');
fprintf('  %s\n', noms{sel});

%% 3. Normalització (cada característica amb mitjana 0 i desviació 1)

mu = mean(patrons(:, sel), 1);
sigma = std(patrons(:, sel), 0, 1);
sigma(sigma == 0) = 1;
Z = (patrons(:, sel) - mu) ./ sigma;

%% 4. Validació creuada per imatges
% Les línies d'una mateixa imatge s'assemblen: si n'hi hagués a
% l'entrenament i a la prova, l'encert sortiria massa alt.

imatges = unique(imatgeMostra);
plec = zeros(size(imatgeMostra));
for i = 1:numel(imatges)
    plec(imatgeMostra == imatges(i)) = mod(i - 1, nPlecs) + 1;
end

prediccio = classes;
for p = 1:nPlecs
    prova = (plec == p);
    if ~any(prova) || all(prova)
        continue;
    end
    m = fitcknn(Z(~prova, :), classes(~prova), 'NumNeighbors', K);
    prediccio(prova) = predict(m, Z(prova, :));
end

encert = mean(prediccio == classes);
fprintf('\nEncert amb validació creuada (%d plecs): %.1f%%\n', nPlecs, 100 * encert);
figure, confusionchart(classes, prediccio), title('Matriu de confusió (validació creuada)')

for c = categories(classes)'
    esC = (classes == c{1});
    fprintf('  %-10s recall %.1f%%  (%d línies)\n', c{1}, ...
        100 * mean(prediccio(esC) == classes(esC)), nnz(esC));
end

%% 5. Model final amb totes les dades

model = fitcknn(Z, classes, 'NumNeighbors', K);
save(fitxerSortida, 'model', 'sel', 'mu', 'sigma', 'noms', 'encert');
fprintf('\nModel desat a %s\n', fitxerSortida);
