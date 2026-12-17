function bw = binaritza(tiquet, mascaraTiquet)
% BINARITZA  Separa el text del paper: top-hat + Otsu (P9, P11).
%   bw = binaritza(tiquet, mascaraTiquet). El text queda a 1.

%% 1) Top-hat: treiem les ombres
% Com els grans d'arròs de la P11, però el text és fosc sobre clar: el
% tancament treu les lletres i deixa només el fons amb les ombres.
r = round(size(tiquet,2) / 60);
fons = imclose(tiquet, strel('disk', r));
text = fons - tiquet;                        % black top-hat: text clar
text(~mascaraTiquet) = 0;                    % fora del paper no hi ha text
text = imadjust(text);                       % P3: estirem el contrast

%% 2) Otsu (P11)
bw = im2bw(text, graythresh(text));
end
