function caixes = enquadra_text(bw)
% ENQUADRA_TEXT  Una caixa per cada bloc de text (P9, P11).
%   caixes = enquadra_text(bw). Cada fila és [x y amplada alçada], el
%   format de BoundingBox de regionprops.

%% 1) Treiem el soroll i mesurem l'alçada de les lletres (P11 labeling)
bw = bwareaopen(bw, 10);                     % punts aïllats fora
L = bwlabel(bw);
props = regionprops(L, 'BoundingBox');
caixesLletres = cat(1, props.BoundingBox);
if isempty(caixesLletres)
    caixes = zeros(0, 4);
    return;
end
h = median(caixesLletres(:,4));              % alçada típica d'una lletra

% Taques massa altes (ombres, vores del paper, logotips) fora
massaAltes = find(caixesLletres(:,4) > 4*h);
bw(ismember(L, massaAltes)) = 0;

%% 2) Unim les lletres en blocs (P9: tancament amb un rectangle)
% Horitzontal i curt: uneix les lletres d'una paraula i les paraules
% properes, però no salta l'espai gran entre la descripció i el preu.
ee = strel('rectangle', [1, round(1.5*h)]);
blocs = imclose(bw, ee);

%% 3) Caixa de cada bloc (P11 regionprops)
L = bwlabel(blocs);
props = regionprops(L, 'BoundingBox');
caixes = cat(1, props.BoundingBox);

% Ens quedem amb els blocs que semblen text: prou alts i no massa
caixes = caixes(caixes(:,4) > 0.5*h & caixes(:,4) < 3*h, :);
end
