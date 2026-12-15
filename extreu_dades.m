function [dades, trets] = extreu_dades(paraules, caixes, opc)
%EXTREU_DADES  Local, articles amb preu, total i relació entre ells.
%   [dades, trets] = extreu_dades(paraules, caixes, opc). Si opc.classes
%   té la classe de cada paraula (capcalera, article, total, altres), el
%   classificador decideix on buscar cada dada; si no, ho fan les regles.
%   trets: per a cada línia, si té preu i quines paraules clau hi apareixen.

    if nargin < 3
        opc = struct();
    end
    opc = completaOpcions(opc);

    dades = struct('linies', {cell(0, 1)}, 'local', '', 'iLocal', NaN, ...
        'articles', struct('descripcio', {}, 'preu', {}, 'linia', {}), ...
        'sumaArticles', 0, 'total', NaN, 'iTotal', NaN, ...
        'confiancaTotal', '', 'subtotal', NaN, 'relacio', '', ...
        'caixesLinies', zeros(0, 4), 'classesLinies', {cell(0, 1)});
    trets = struct('tePreu', {}, 'clauTotal', {}, 'clauSubtotal', {}, ...
        'exclosa', {}, 'meta', {}, 'adreca', {});

    if isempty(paraules)
        dades.relacio = 'No s''ha llegit cap text.';
        return;
    end

    %% 1. Línies

    [linies, grups] = agrupaLinies(paraules, caixes, opc.toleranciaLinia);
    nL = numel(linies);
    dades.linies = {linies.text}';
    dades.caixesLinies = reshape([linies.caixa], 4, [])';

    % Classe de cada línia: la més freqüent entre les seves paraules.
    classe = repmat({''}, nL, 1);
    usaClasses = isfield(opc, 'classes') && numel(opc.classes) == numel(paraules);
    if usaClasses
        for i = 1:nL
            c = opc.classes(grups{i});
            c = c(~cellfun(@isempty, c));
            if ~isempty(c)
                [noms, ~, j] = unique(c);
                classe{i} = noms{mode(j)};
            end
        end
        usaClasses = any(~cellfun(@isempty, classe));
    end
    dades.classesLinies = classe;
    esClasse = @(nom) strcmp(classe, nom);

    % Informació de cada línia.
    textNorm  = cell(nL, 1);
    imports   = cell(nL, 1);
    nLletres  = zeros(nL, 1);
    esTotal   = false(nL, 1);
    esSubtot  = false(nL, 1);
    esExclosa = false(nL, 1);
    esMeta    = false(nL, 1);

    for i = 1:nL
        textNorm{i} = normalitza(linies(i).text);
        imports{i} = trobaImports(linies(i).text);
        nLletres(i) = sum(isletter(treuImports(linies(i).text)));

        esSubtot(i)  = conte(textNorm{i}, opc.clausSubtotal);
        esExclosa(i) = conte(textNorm{i}, opc.clausExcloses) || ...
            (conte(textNorm{i}, opc.clausImpostos) && ~conte(textNorm{i}, opc.clausIncloses));
        esTotal(i)   = conte(textNorm{i}, opc.clausTotal) && ~esSubtot(i) && ~esExclosa(i);
        esMeta(i)    = conte(textNorm{i}, opc.clausMeta);

        trets(i).tePreu       = ~isempty(imports{i});
        trets(i).clauTotal    = conte(textNorm{i}, opc.clausTotal);
        trets(i).clauSubtotal = esSubtot(i);
        trets(i).exclosa      = esExclosa(i);
        trets(i).meta         = esMeta(i);
        trets(i).adreca       = conte(textNorm{i}, opc.clausAdreca);
    end

    %% 2. Total

    % Amb classificador, les línies de classe "total"; si cap no té import,
    % les de paraula clau.
    candidats = zeros(0, 2);   % [import, línia]
    if usaClasses
        for i = find(esClasse('total') & ~esSubtot & ~esExclosa)'
            if ~isempty(imports{i})
                candidats(end+1, :) = [max(imports{i}), i]; %#ok<AGROW>
            end
        end
    end
    if isempty(candidats)
        for i = find(esTotal)'
            if ~isempty(imports{i})
                % El més gran: si l'OCR ajunta dues línies ("Total 30.76
                % 2.28"), el total és el valor més alt.
                candidats(end+1, :) = [max(imports{i}), i]; %#ok<AGROW>
            elseif i < nL && ~isempty(imports{i+1}) && nLletres(i+1) < 3
                % "TOTAL" en una línia i l'import a la següent.
                candidats(end+1, :) = [imports{i+1}(end), i]; %#ok<AGROW>
            end
        end
    end

    if ~isempty(candidats)
        [dades.total, k] = max(candidats(:, 1));
        dades.iTotal = candidats(k, 2);
        dades.confiancaTotal = 'alta';
        if usaClasses && strcmp(classe{dades.iTotal}, 'total')
            dades.confiancaTotal = 'classificador';
        end
    else
        % Sense paraula clau: import més gran fora de línies excloses.
        millor = -Inf;
        for i = 1:nL
            if ~isempty(imports{i}) && ~esExclosa(i) && ~esSubtot(i) && ...
                    max(imports{i}) > millor
                millor = max(imports{i});
                dades.iTotal = i;
            end
        end
        if isfinite(millor)
            dades.total = millor;
            dades.confiancaTotal = 'baixa';
        end
    end

    % Subtotal (només per relacionar-lo amb la suma dels articles). Es
    % pren el primer: alguns tiquets repeten "Sub Total" després dels
    % impostos, i el que correspon als articles és el que els segueix.
    for i = find(esSubtot)'
        if ~isempty(imports{i})
            dades.subtotal = imports{i}(end);
            break;
        end
    end

    %% 3. Nom del local

    primerImport = find(~cellfun(@isempty, imports), 1);
    if isempty(primerImport)
        primerImport = nL + 1;
    end
    limit = min([opc.liniesCapcalera, primerImport - 1, nL]);
    candidatsLocal = 1:limit;
    if usaClasses && any(esClasse('capcalera'))
        candidatsLocal = find(esClasse('capcalera'))';
    end

    millorAlcada = -Inf;
    for i = candidatsLocal
        senseEspais = regexprep(linies(i).text, '\s', '');
        if nLletres(i) < 3 || isempty(senseEspais)
            continue;
        end
        proporcio = nLletres(i) / numel(senseEspais);
        % Forma de paraula: l'OCR de logotips o de línies decoratives dona
        % moltes "paraules" d'una o dues lletres ("HM A He Th") o una de
        % molt llarga ("teeenttreretntrim...").
        mots = strsplit(strtrim(linies(i).text));
        lletresMot = cellfun(@(m) sum(isletter(m)), mots);
        if mean(lletresMot) < opc.lletresPerMotLocal || ...
                max(lletresMot) > opc.motMaxLocal
            continue;
        end
        % Quatre xifres seguides: codi postal, telèfon o NIF.
        if ~isempty(regexp(linies(i).text, '\d{4,}', 'once'))
            continue;
        end
        if proporcio < opc.proporcioLletresLocal || ...
                conte(textNorm{i}, opc.clausGeneriques) || ...
                conte(textNorm{i}, opc.clausAdreca) || esMeta(i)
            continue;
        end
        if linies(i).alcada > millorAlcada * (1 + opc.margeAlcada)
            millorAlcada = linies(i).alcada;
            dades.local = strtrim(linies(i).text);
            dades.iLocal = i;
        end
    end

    %% 4. Articles

    inici = 1;
    if ~isnan(dades.iLocal)
        inici = dades.iLocal + 1;
    end
    % Els articles acaben a la primera línia de subtotal o de total que
    % tingui import (una capçalera de columna "IMPORT" no compta).
    fi = nL;
    limitsFi = find(esSubtot & ~cellfun(@isempty, imports));
    if ~isempty(candidats)
        limitsFi = [limitsFi; candidats(:, 2)];
    end
    if ~isempty(limitsFi)
        fi = min(limitsFi) - 1;
    end

    zona = inici:fi;
    if usaClasses && any(esClasse('article'))
        zona = find(esClasse('article'))';
    end

    descPendent = '';
    for i = zona
        desc = netejaDescripcio(linies(i).text);

        if isempty(imports{i})
            % Possible descripció d'un article amb el preu a la línia següent.
            if nLletres(i) >= 3 && ~esMeta(i) && ~esExclosa(i)
                descPendent = desc;
            else
                descPendent = '';
            end
            continue;
        end

        if esMeta(i) || esExclosa(i) || esTotal(i) || esSubtot(i)
            descPendent = '';
            continue;
        end

        if nLletres(i) < 3
            if isempty(descPendent)
                continue;        % import sense descripció
            end
            desc = descPendent;  % descripció a la línia anterior
        end

        dades.articles(end+1) = struct('descripcio', desc, ...
            'preu', imports{i}(end), 'linia', i);
        descPendent = '';
    end

    %% 5. Relació entre articles i total

    if ~isempty(dades.articles)
        dades.sumaArticles = sum([dades.articles.preu]);
    end
    dades.relacio = relaciona(dades, opc.toleranciaSuma);
end


%% ------------------------------------------------------------------------
%% Opcions

function opc = completaOpcions(opc)
    d.toleranciaLinia       = 0.5;   % fracció de l'alçada per ser la mateixa línia
    d.liniesCapcalera       = 6;     % línies on es busca el nom del local
    d.proporcioLletresLocal = 0.6;   % lletres / caràcters del nom del local
    d.margeAlcada           = 0.05;  % cal ser un 5% més alt per canviar de candidat
    d.lletresPerMotLocal    = 2.5;   % mitjana mínima de lletres per paraula
    d.motMaxLocal           = 20;    % paraula més llarga admesa al nom
    d.toleranciaSuma        = 0.02;  % diferència acceptada entre suma i total

    % Paraules clau (normalitzades: majúscules, sense accents).
    d.clausTotal = {'TOTAL', 'TOTALE', 'TOTALS', 'IMPORT', 'IMPORTE', ...
        'SUMA', 'SUMME', 'GESAMT', 'MONTANT', 'A PAGAR', 'A PAYER', ...
        'AMOUNT DUE', 'BALANCE DUE', 'GRAND TOTAL'};
    d.clausSubtotal = {'SUBTOTAL', 'SUB TOTAL', 'SUBTOTALE', 'ZWISCHENSUMME'};
    d.clausExcloses = {'TOTAL QTY', 'TOTAL QUANTITY', 'TOTAL ITEM', 'TOTAL ITEMS', ...
        'TOTAL ARTICLES', 'TOTAL ARTICULOS', 'TOTAL UNITATS', 'TOTAL UNIDADES', ...
        'QTY', 'CHANGE', 'CANVI', 'CAMBIO', 'CAMBIO DEVUELTO', 'CASH', ...
        'EFECTIVO', 'EFECTIU', 'ROUNDING', 'ROUNDING ADJ', 'REDONDEO', ...
        'ARRODONIMENT', 'DESCOMPTE', 'DESCUENTO', 'DISCOUNT', 'SAVING', ...
        'SAVINGS', 'TENDERED', 'PAID', 'PAGAT', 'PAGADO', 'ENTREGAT', ...
        'ENTREGADO', 'TARJETA', 'TARGETA', 'CARD', 'VISA', 'MASTERCARD', ...
        'BASE', 'BASE IMPONIBLE', 'EXCL', 'EXCLUSIVE', 'EXCLUDING', ...
        'TAXABLE', 'TIP', 'TIPS', 'GRATUITY', 'PROPINA', 'SUGGESTED'};
    d.clausImpostos = {'TAX', 'GST', 'VAT', 'IVA', 'MWST', 'TVA', 'SST'};
    d.clausIncloses = {'INCL', 'INCLUSIVE', 'INCLUDING', 'INC', 'INCLUIDO', 'INCLOS'};
    d.clausMeta = {'TEL', 'TELF', 'TELEFON', 'TELEFONO', 'PHONE', 'FAX', ...
        'DATE', 'DATA', 'FECHA', 'TIME', 'HORA', 'NIF', 'CIF', 'NIE', ...
        'REG NO', 'CO NO', 'COMPANY NO', 'INVOICE', 'FACTURA', 'TICKET', ...
        'RECEIPT', 'CAJA', 'CAIXA', 'MESA', 'TABLE', 'CASHIER', 'CAJERO', ...
        'CAIXER', 'OPERADOR', 'VENDEDOR', 'DOC NO', 'BILL NO', 'ORDER NO', ...
        'SERVER', 'CAMARERO', 'CAMBRER', 'GUESTS', 'PAX'};
    d.clausGeneriques = {'FACTURA', 'FACTURA SIMPLIFICADA', 'TICKET', ...
        'RECEIPT', 'TAX INVOICE', 'INVOICE', 'SIMPLIFIED TAX INVOICE', ...
        'WELCOME', 'BENVINGUTS', 'BIENVENIDO', 'BIENVENIDOS', 'GRACIES', ...
        'GRACIAS', 'THANK', 'THANK YOU', 'COPIA', 'COPY', 'DUPLICADO'};
    d.clausAdreca = {'CARRER', 'CALLE', 'C', 'AVDA', 'AV', 'AVINGUDA', ...
        'AVENIDA', 'PLACA', 'PLAZA', 'PASSEIG', 'PASEO', 'JALAN', 'JLN', ...
        'ROAD', 'RD', 'STREET', 'ST', 'LOT', 'NO', 'TAMAN', 'CP'};

    camps = fieldnames(d);
    for i = 1:numel(camps)
        if ~isfield(opc, camps{i})
            opc.(camps{i}) = d.(camps{i});
        end
    end
end


%% ------------------------------------------------------------------------
%% Línies

function [linies, grups] = agrupaLinies(paraules, caixes, tolerancia)
    % Agrupa les zones que tenen el centre vertical a prop.
    paraules = paraules(:);
    yc = (caixes(:, 2) + caixes(:, 4)) / 2;
    h  = max(caixes(:, 4) - caixes(:, 2), 1);
    [~, ordre] = sort(yc);

    grups = {};
    actual = ordre(1);
    for k = 2:numel(ordre)
        i = ordre(k);
        if abs(yc(i) - mean(yc(actual))) < tolerancia * max(median(h(actual)), h(i))
            actual(end+1) = i; %#ok<AGROW>
        else
            grups{end+1} = actual; %#ok<AGROW>
            actual = i;
        end
    end
    grups{end+1} = actual;

    linies = struct('text', {}, 'caixa', {}, 'alcada', {});
    for g = 1:numel(grups)
        idx = grups{g};
        [~, perX] = sort(caixes(idx, 1));
        idx = idx(perX);
        grups{g} = idx;
        linies(g).text   = strjoin(paraules(idx)', ' ');
        linies(g).caixa  = [min(caixes(idx, 1)), min(caixes(idx, 2)), ...
                            max(caixes(idx, 3)), max(caixes(idx, 4))];
        linies(g).alcada = median(h(idx));
    end
end


%% ------------------------------------------------------------------------
%% Text i imports

function patro = patroImport()
    % Import amb dues xifres decimals, amb signe i separador de milers
    % opcionals. No ha d'anar precedit ni seguit d'altres xifres o
    % separadors (descarta dates com 19.10.2018) ni d'un percentatge.
    % Els grups tenen nom: amb 'tokens', un signe buit pot no aparèixer i
    % desplaçar la resta de grups.
    % L'OCR sovint posa un espai al costat del punt decimal ("28. 00",
    % "46 .00"); s'accepta amb el punt però no amb la coma, perquè "26, 15"
    % sol ser text (dates, llistes).
    patro = ['(?<![\d.,])(?<signe>-?)(?<sencer>\d{1,3}(?:[.,]\d{3})+|\d+)' ...
             '(?: ?\.|\. |,)(?<decimals>\d{2})(?!\d)(?![.,]\d)(?!\s?%)'];
end

function valors = trobaImports(text)
    trobats = regexp(text, patroImport(), 'names');
    valors = zeros(1, numel(trobats));
    for k = 1:numel(trobats)
        sencer = regexprep(trobats(k).sencer, '[.,]', '');
        valors(k) = str2double(sencer) + str2double(trobats(k).decimals) / 100;
        if strcmp(trobats(k).signe, '-')
            valors(k) = -valors(k);
        end
    end
end

function text = treuImports(text)
    text = regexprep(text, patroImport(), ' ');
end

function desc = netejaDescripcio(text)
    % Treu els imports i la quantitat final ("2 X", "3 x", "1*").
    desc = regexprep(treuImports(text), '\s+', ' ');
    desc = regexprep(desc, '\s*\d+\s*[xX*]\s*$', '');
    desc = strtrim(desc);
end

function t = normalitza(t)
    % Majúscules, sense accents, només lletres i xifres separades per espais.
    % Les lletres accentuades s'escriuen amb el seu codi (À = 192...) perquè
    % el resultat no depengui de la codificació amb què es llegeix el .m.
    t = upper(t);
    origen = char([192:196, 200:203, 204:207, 210:214, 217:220, 199, 209]);
    desti  = 'AAAAAEEEEIIIIOOOOOUUUUCN';
    for k = 1:numel(origen)
        t(t == origen(k)) = desti(k);
    end
    t = strtrim(regexprep(t, '[^0-9A-Z]+', ' '));
end

function tf = conte(textNormalitzat, claus)
    % Cert si alguna clau apareix com a paraula o seqüència de paraules.
    text = [' ' textNormalitzat ' '];
    tf = any(cellfun(@(c) contains(text, [' ' c ' ']), claus));
end


%% ------------------------------------------------------------------------
%% Relació

function frase = relaciona(dades, tolerancia)
    n = numel(dades.articles);
    if isnan(dades.total) && n == 0
        frase = 'No s''ha trobat ni el total ni cap article.';
    elseif isnan(dades.total)
        frase = sprintf('No s''ha trobat el total; els %d articles sumen %.2f.', ...
            n, dades.sumaArticles);
    elseif n == 0
        frase = 'No s''ha trobat cap article per comparar amb el total.';
    elseif abs(dades.sumaArticles - dades.total) <= tolerancia
        frase = sprintf('La suma dels %d articles (%.2f) coincideix amb el total.', ...
            n, dades.sumaArticles);
    elseif ~isnan(dades.subtotal) && ...
            abs(dades.sumaArticles - dades.subtotal) <= tolerancia
        frase = sprintf(['La suma dels %d articles (%.2f) coincideix amb el ' ...
            'subtotal; la diferència amb el total (%.2f) deu ser d''impostos, ' ...
            'descomptes o arrodoniment.'], n, dades.sumaArticles, ...
            dades.total - dades.sumaArticles);
    else
        frase = sprintf(['La suma dels %d articles (%.2f) no coincideix amb el ' ...
            'total (diferència de %.2f): falten articles o se n''han llegit ' ...
            'malament.'], n, dades.sumaArticles, dades.total - dades.sumaArticles);
    end
    if strcmp(dades.confiancaTotal, 'baixa')
        frase = [frase ' (Total de confiança baixa: no s''ha trobat cap ' ...
            'línia de total amb import i s''ha pres l''import més gran.)'];
    end
end
