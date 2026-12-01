% PlotLogic
% -----------------------------------------------------------------------------------
% Save a supplied figure in the selected format(s).
% INPUT:
% params.Output (1=svg, 2=fig, 3=png, 4=none), params.Folder, name, Fig handle.

% OUTPUT:  Writes figure file(s) to params.Folder

function PlotLogic(params, name, Fig)

    % Output and Folder are provided by the calling GUI/driver. This
    % function does not create a directory or choose an output basename.
    selection = params.Output;
    Folder = params.Folder;
    name = string(name);

    if numel(selection) > 1
    % MULTIPLE CHOICES
    if ismember(1,selection)
        saveas(Fig, fullfile(Folder, name + ".svg"));
    end
    if ismember(2,selection)
        drawnow
        saveas(Fig, fullfile(Folder, name + ".fig"));
    end
    if ismember(3,selection)
        saveas(Fig, fullfile(Folder, name + ".png"));
    end

    else
        % SINGLE CHOICE
        if selection == 1
            saveas(Fig, fullfile(Folder, name + ".svg"));
        elseif selection == 2
            drawnow
            saveas(Fig, fullfile(Folder, name + ".fig"));
        elseif selection == 3
            saveas(Fig, fullfile(Folder, name + ".png"));
        elseif selection == 4 %IF NONE Selected
        end
    end


end


