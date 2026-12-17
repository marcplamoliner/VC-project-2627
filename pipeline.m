%% PIPELINE  Preprocessament i enquadre del text d'un tiquet.
% Part obligatòria del projecte. La part opcional és a extensio/.

clear all; close all; clc;

%% Quin tiquet volem mirar?
numTiquet = 1000;                            % de 1000 a 1199

im = imread(fullfile('Dataset', sprintf('%d-receipt.jpg', numTiquet)));

%% 1) Preprocessament: treure el fons, alinear i retallar
[tiquet, mascaraTiquet, gir] = preprocessa(im);

%% 2) Binarització: top-hat + Otsu
bw = binaritza(tiquet, mascaraTiquet);

%% 3) Enquadre del text: una caixa per bloc
caixes = enquadra_text(bw);

%% Visualització
figure;
subplot(1,3,1); imshow(im);     title(sprintf('Tiquet %d', numTiquet));
subplot(1,3,2); imshow(bw);     title('Top-hat + Otsu');
subplot(1,3,3); imshow(tiquet); title(sprintf('Alineat (gir %.1f°), %d blocs', gir, size(caixes,1)));
hold on;
for i = 1:size(caixes,1)
    rectangle('Position', caixes(i,:), 'EdgeColor', 'r');
end
hold off;
