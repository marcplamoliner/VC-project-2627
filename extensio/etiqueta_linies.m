function etiquetes = etiqueta_linies(linies, paraules, caixesT, entitats)
%ETIQUETA_LINIES  Classe correcta de cada línia a partir de l'anotació SROIE.
%   etiquetes = etiqueta_linies(linies, paraules, caixesT, entitats).
%   caixesT són les caixes de l'anotació ja portades al tiquet
%   (porta_caixes). Classes: capcalera, article, total, altres. Una línia
%   que no coincideix amb cap text anotat queda buida i no s'utilitza.
%
%   SROIE anota l'empresa, l'adreça i el total, però no els articles: les
%   línies d'article són les que les regles d'extreu_dades troben sobre la
%   transcripció correcta (sense errors d'OCR).

    nL = numel(linies);
    etiquetes = repmat({''}, nL, 1);
    if nL == 0 || isempty(paraules)
        return;
    end

    %% Classe de cada línia de l'anotació

    dades = extreu_dades(paraules, caixesT);
    nA = numel(dades.linies);
    classeAnot = repmat({'altres'}, nA, 1);

    empresa = normalitzaText(campText(entitats, 'company'));
    adreca  = normalitzaText(campText(entitats, 'address'));
    total   = str2double(campText(entitats, 'total'));

    for j = 1:nA
        t = normalitzaText(dades.linies{j});
        if isempty(t)
            continue;
        end
        if (~isempty(empresa) && contains(empresa, t)) || ...
                (~isempty(adreca) && contains(adreca, t))
            classeAnot{j} = 'capcalera';
        end
    end
    for a = 1:numel(dades.articles)
        classeAnot{dades.articles(a).linia} = 'article';
    end
    % El total: la línia que les regles han triat, si coincideix amb el
    % total anotat.
    if ~isnan(dades.iTotal) && ~isnan(total) && abs(dades.total - total) < 0.01
        classeAnot{dades.iTotal} = 'total';
    end

    %% Cada línia detectada pren la classe de la línia anotada que més s'hi
    %  solapa en vertical.

    caixesL = reshape([linies.caixa], 4, [])';
    for i = 1:nL
        solap = min(caixesL(i, 4), dades.caixesLinies(:, 4)) - ...
                max(caixesL(i, 2), dades.caixesLinies(:, 2));
        alt = min(caixesL(i, 4) - caixesL(i, 2), ...
                  dades.caixesLinies(:, 4) - dades.caixesLinies(:, 2));
        fraccio = solap ./ max(alt, 1);
        [millor, j] = max(fraccio);
        if millor >= 0.5
            etiquetes{i} = classeAnot{j};
        end
    end
end


function v = campText(entitats, camp)
    v = '';
    if isfield(entitats, camp) && ischar(entitats.(camp))
        v = entitats.(camp);
    end
end

function t = normalitzaText(t)
    t = strtrim(regexprep(upper(t), '[^0-9A-Z]+', ' '));
end
