function rgb = dibuixa_linies(tiquet, linies, classes)
%DIBUIXA_LINIES  Dibuixa la caixa de cada línia de text sobre el tiquet.
%   rgb = dibuixa_linies(tiquet, linies) les dibuixa en taronja.
%   rgb = dibuixa_linies(tiquet, linies, classes) fa servir el color de la
%   classe de cada línia (capcalera, article, total, altres).

    if nargin < 3
        classes = repmat({''}, numel(linies), 1);
    end
    colors = struct('capcalera', [0 0.6 0], 'article', [0 0.3 1], ...
        'total', [0.9 0 0], 'altres', [0.6 0.6 0.6]);

    rgb = repmat(im2double(tiquet), [1 1 3]);
    [Ht, Wt] = size(tiquet);
    for i = 1:numel(linies)
        c = round(linies(i).caixa);
        x0 = max(1, c(1)); x1 = min(Wt, c(3));
        y0 = max(1, c(2)); y1 = min(Ht, c(4));
        color = [1 0.5 0];                          % sense classe
        if ~isempty(classes{i}) && isfield(colors, classes{i})
            color = colors.(classes{i});
        end
        for canal = 1:3
            rgb(y0:y1, [x0 x1], canal) = color(canal);
            rgb([y0 y1], x0:x1, canal) = color(canal);
        end
    end
end
