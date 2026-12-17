function caixesT = porta_caixes(caixes, tform)
%PORTA_CAIXES  Porta caixes [x0 y0 x1 y1] (origen 0) de la imatge original
%   al tiquet alineat amb la transformació del preprocessament (P19:
%   transformPointsForward). Cada caixa passa a ser la capsa que conté les
%   seves quatre cantonades transformades.

    caixesT = zeros(size(caixes, 1), 4);
    if isempty(caixes)
        return;
    end

    % Coordenades amb origen 1 (la vora del primer píxel és 0.5).
    x0 = caixes(:, 1) + 0.5;  y0 = caixes(:, 2) + 0.5;
    x1 = caixes(:, 3) + 0.5;  y1 = caixes(:, 4) + 0.5;

    [ax, ay] = transformPointsForward(tform, x0, y0);
    [bx, by] = transformPointsForward(tform, x1, y0);
    [cx, cy] = transformPointsForward(tform, x1, y1);
    [dx, dy] = transformPointsForward(tform, x0, y1);

    xs = [ax bx cx dx];
    ys = [ay by cy dy];
    caixesT = [min(xs, [], 2), min(ys, [], 2), max(xs, [], 2), max(ys, [], 2)] - 0.5;
end
