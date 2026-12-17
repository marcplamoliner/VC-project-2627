function classes = classifica_linies(classificador, X)
%CLASSIFICA_LINIES  Classe de cada línia amb el model de entrena_classificador.
%   classes = classifica_linies(classificador, X), on classificador és el
%   que es carrega de classificador.mat i X la sortida de descriptors_linies.

    % Les mateixes característiques i la mateixa normalització que a
    % l'entrenament.
    Z = (X(:, classificador.sel) - classificador.mu) ./ classificador.sigma;
    prediccio = predict(classificador.model, Z);
    classes = cellstr(prediccio);
    classes = classes(:);
end
