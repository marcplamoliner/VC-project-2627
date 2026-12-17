function [paraules, caixes, entitats] = llegeix_anotacio(rutaJSON)
%LLEGEIX_ANOTACIO  Llegeix el JSON d'un tiquet de SROIE.
%   [paraules, caixes, entitats] = llegeix_anotacio(rutaJSON)

    fid = fopen(rutaJSON, 'r', 'n', 'UTF-8');
    if fid < 0
        error('No es pot obrir %s', rutaJSON);
    end
    contingut = fread(fid, '*char')';
    fclose(fid);
    anot = jsondecode(contingut);

    paraules = cell(0, 1);
    caixes = zeros(0, 4);
    entitats = struct();

    if isfield(anot, 'words')
        paraules = anot.words;
        if ischar(paraules)
            paraules = {paraules};
        end
        paraules = paraules(:);
    end
    if isfield(anot, 'bboxes') && ~isempty(anot.bboxes)
        caixes = anot.bboxes;
        if iscell(caixes)           % files de mida diferent
            caixes = cell2mat(cellfun(@(c) reshape(c, 1, []), caixes, ...
                'UniformOutput', false));
        end
        caixes = double(reshape(caixes, [], 4));
    end
    if isfield(anot, 'entities') && isstruct(anot.entities)
        entitats = anot.entities;
    end

    if numel(paraules) ~= size(caixes, 1)
        [~, nom, ext] = fileparts(rutaJSON);
        fprintf('  %s%s: %d textos però %d caixes; s''usen les primeres\n', ...
            nom, ext, numel(paraules), size(caixes, 1));
        n = min(numel(paraules), size(caixes, 1));
        paraules = paraules(1:n);
        caixes = caixes(1:n, :);
    end
end
