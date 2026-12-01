% TraceHeatmap
% --------------------------------------------------------------------------------------
% Plot fluorescence heatmap with one row per retained trace.
% INPUT:   
% currDataFilt [time x cells], name, params.Time [hours] and output settings.
% 
% OUTPUT:  
% Saved heatmap figure; no numeric return.
% NOTE: An input value -1 is treated as a missing sentinel here; confirm this convention is valid
%          for a particular experiment.

function TraceHeatmap(currDataFilt, name, params)

    figure;
    % Clean name
    name2 = strrep(name, "_", '');
    %Handle invalid values
    % VET: -1 is treated as a sentinel. If -1 can be a true normalized
    % fluorescence value for this experiment, revisit this convention.
    currDataFilt(currDataFilt == -1) = NaN;
    currDataFilt = transpose(currDataFilt); %Want it in rows to match other plots
    %create heatmap
    h = heatmap(currDataFilt);

    title(name2 + " Heatmap")
    xlabel('Elapsed time (h)');
    ylabel('Samples');

    %Color scaling
    validData = currDataFilt(~isnan(currDataFilt));

    if ~isempty(validData)
        climLow = prctile(validData, 1);
        climHigh = prctile(validData, 99);
        h.ColorLimits = [climLow climHigh];
    end

    % Tick logic
    numX = size(currDataFilt, 2); % samples
    numY = size(currDataFilt, 1); % timepoints

    xticks = 1:max(1, round(numX/20)):numX;
    yticks = 1:max(1, round(numY/20)):numY;

    h.XDisplayLabels = repmat(" ", 1, numX);
    h.YDisplayLabels = repmat(" ", numY, 1);

    %Heatmap object is super weird in terms of the axis ticks, and it requires this awfulness to plot
    %correctly. If you are reading this and figure something better out,
    %please email me and tell me how you did it because I would be
    %FASCINATED to know!
    % Heatmap coordinates stay discrete, but display elapsed HOURS.
    elapsedHours = (xticks-1) * params.Time/(numX-1);
    h.XDisplayLabels(xticks) = cellstr(string(round(elapsedHours,2)));
    h.YDisplayLabels(yticks) = cellstr(num2str((yticks)'));

    %Another note, this object doesn't create a figure number in the actual
    %MATLAB plotting output for some reason. It's not a big deal, but its
    %there.

    % Colormap
    colormap(jet);
    colorbar;

    % save/export
    Utils.PlotLogic(params, (name + "_Heatmap"), gcf)
end
