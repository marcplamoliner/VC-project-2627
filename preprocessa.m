function [tiquet, mascaraTiquet, gir] = preprocessa(im)
% PREPROCESSA  Treu el fons, alinea i retalla el tiquet (versió del 19/11).
%   [tiquet, mascaraTiquet, gir] = preprocessa(im)

%% 0) Reducció de mida
if size(im,3) == 1, im = repmat(im, [1 1 3]); end   % si ve en gris, la fem de 3 canals
escala = 800 / max(size(im,1), size(im,2));
im = im2double(imresize(im, escala));

%% 1) Treure el fons
% "Blancor": alta si el píxel és clar (V) i poc saturat (S) -> paper
hsv = rgb2hsv(im);
S = hsv(:,:,2);
V = hsv(:,:,3);
blancor = V .* (1 - S);
blancor = medfilt2(blancor, [5 5]);          % P4: treiem soroll abans d'Otsu

% Otsu (P11)
bw = blancor > graythresh(blancor);

% Neteja morfològica (P8, LAB9)
r = round(size(bw,1) / 150);
bw = imclose(bw, strel('disk', r));          % tapa les lletres
bw = imfill(bw, 'holes');                    % omple l'interior del paper
bw = imopen(bw, strel('disk', 2*r));         % talla unions primes

% Regió més gran = tiquet (P8 labeling)
L = bwlabel(bw);
props = regionprops(L, 'Area');
[~, iMax] = max([props.Area]);
mascara = (L == iMax);

% El tiquet omple tota la foto?
fraccio = mean(mascara(:));
vores = [mean(mascara(1,:)), mean(mascara(end,:)), ...
    mean(mascara(:,1)), mean(mascara(:,end))];
senseFons = (fraccio > 0.85) || (sum(vores > 0.5) >= 3);
if senseFons
    mascara = true(size(mascara));
end

%% 2) Passem a gris i eliminem el fons
gris = rgb2gray(im);
gris(~mascara) = 1;                          % el fons passa a ser blanc
gris = medfilt2(gris, [5 5]);                % P4

%% 3) Alineació: rotació + retall
if senseFons
    tiquet = gris;                           % no hi ha fons: no girem
    mascaraTiquet = mascara;
    gir = 0;
else
    % Angle de l'eix llarg del tiquet (P13)
    props = regionprops(mascara, 'Orientation');
    gir = 90 - props(1).Orientation;         % el volem vertical (90°)
    if gir > 90, gir = gir - 180; end        % el gir més curt

    % Girem (P3). Truc: girem la imatge invertida perquè les
    % cantonades noves surtin blanques en lloc de negres
    grisRot    = 1 - imrotate(1 - gris, gir, 'bilinear', 'loose');
    mascaraRot = imrotate(mascara, gir, 'nearest', 'loose');

    % Retallem la caixa contenidora
    props = regionprops(mascaraRot, 'BoundingBox');
    tiquet = imcrop(grisRot, props(1).BoundingBox);
    mascaraTiquet = imcrop(mascaraRot, props(1).BoundingBox);
end
end
