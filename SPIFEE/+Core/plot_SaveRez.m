% plot_SaveRez
% ------------------------------------------------------------
% Generates visualizations and compiles final results structure.
% Calls a lot of the utils functions and things from the ANALYSIS section
% of the GUI
%
%  Per-condition feature storage
%  Mean trace visualization
%  (optional) Heatmaps and optional plots
%  (optional) per condition clustering
%  (optional) 1st Peak Features / means 
%  Saving results
%
% Input:
%   analysisStruct - aggregated analysis results
%   params - processing5 parameters
%
% Output:
%   results - final structured output for downstream use

function results = plot_SaveRez(analysisStruct, params)

results = struct;
results.ReleaseVersion = "SPIFEE_v1.0_2026-11-13";
results.FeatureTimeConvention = "Time from first to last frame, in hours";
fs = analysisStruct.featureStruct;
FeatureNames = ["Height","LocationHours","Width","Prominence","Frequency", ...
    "Integral","Peak#","Trace#","AvgMax","AvgMin", ...
    "Peak over Basal","NumPeaks"];

% Per Condition
for i=1:length(fs)
    name = fs(i).Fullname;
    results.(name).Features = fs(i).Features;
    results.(name).PeakSampleIndices = fs(i).PeakSampleIndices;
    nTime = size(fs(i).Smoothed,1);
    results.(name).SampleTimeHours = (0:nTime-1)' * (params.Time/(nTime-1));

    %Each feature keeps its actual unit, including signal*hours for AUC.
    results.(name).FeatureUnits = table( ...
        ["Height";"LocationHours";"Width";"Prominence";"Frequency"; ...
         "Integral";"Peak#";"Trace#";"AvgMax";"AvgMin"; ...
         "Peak over Basal";"NumPeaks"], ...
        ["signal";"h";"h";"signal";"h^-1";"signal*h"; ...
         "count";"ID";"signal";"signal";"dimensionless";"count"], ...
        'VariableNames', {'Feature','Unit'});
    
    results.(name).FullFiltTraces = fs(i).Filtered;
    results.(name).SmoothedTraces = fs(i).Smoothed;
    results.(name).TracesUsedID = fs(i).IDs;
    results.(name).DataProcessing_Info = fs(i).DataProcessing_Info;
    results.(name).TraceQC = fs(i).TraceQC;
    results.(name).ThresholdsByTrace = fs(i).ThresholdsByTrace;
    results.(name).PeakEvents = fs(i).PeakEvents;
    results.(name).TraceSummary = fs(i).TraceSummary;
    results.(name).TracesWithPeaks = fs(i).TracesWithPeaks;
    results.(name).TracesWithoutPeaks = fs(i).TracesWithoutPeaks;
    results.(name).PeakParameters = fs(i).Details;

    % Event-level means
    if ~isempty(fs(i).Means) %Checks if field exists and if its empty
        FeatureNames = fs(i).Features.Properties.RowNames;
        T = array2table(fs(i).Means,'RowNames',FeatureNames,'VariableNames',"Averages");
        T([2,7:12],:) = []; %Get rid of book keeping features for the ouptut
        results.(name).Means = T;
        if ~isempty(fs(i).AvgTrace)
            results.(name).AvgTrace = fs(i).AvgTrace;
        end
    end

    % Heatmap
    if params.Heats == 1
        Utils.TraceHeatmap(fs(i).Filtered, fs(i).name, params);
    end

    %Clust Single
    %Run clust on smoothed or filtered?
    if params.Clusters == 1
        %Pass the trace-level table so cluster means use cells, not events.
        [SoloPercents, SoloClustIDX, SoloClustMeans, SoloAssignments] = Utils.ConditionClusteringFig( ...
            params, fs(i).name, fs(i).Filtered, fs(i).FeatsRaw, ...
            FeatureNames, fs(i).TraceSummary);
        
        results.(name).SoloPercents = SoloPercents;
        results.(name).SoloClustIDX = SoloClustIDX;
        results.(name).SoloClustMeans = SoloClustMeans;
        results.(name).SoloClustAssignments = SoloAssignments;
    end

    %Clust Eval
    if params.Eval == 1
        Utils.ClustEvalFig(params,fs(i).Filtered,fs(i).name, ...
            fs(i).FeatsRaw,FeatureNames);
    end



end

% First-peak summary: one first detected peak per contributing cell.
if isfield(params,'FirstPeak') && params.FirstPeak
    numExp = numel(fs);
    FeatureNames = ["Height","LocationHours","Width","Prominence", ...
        "Frequency","Integral","Peak#","Trace#","AvgMax", ...
        "AvgMin","Peak over Basal","NumPeaks"];
    firstPeakMeans = NaN(12,numExp);
    for j=1:numExp
        fraw = fs(j).FeatsRaw;
        if ~isempty(fraw)
            firstEvents = fraw(:,fraw(7,:)==1);
            firstPeakMeans(:,j)=mean(firstEvents,2,'omitnan');
        end
    end
    firstPeakMeans = array2table(firstPeakMeans, ...
        'RowNames',cellstr(FeatureNames), ...
        'VariableNames',cellstr(analysisStruct.names));
    firstPeakMeans([7:12],:) = [];
    results.FirstPeakMeans = firstPeakMeans;
end

% Combined
results.AnalysisOrder = cellstr(analysisStruct.names);
nFiles = length(fs);

%PreAlloc
if params.Avg
    traceLen = length(fs(1).AvgTrace);
    avgTraces = zeros(traceLen, nFiles);
    SDTraces = zeros(traceLen, nFiles); % SD of SMOOTHED traces, consistent with mean.
end

% Averages: SD band for one/two conditions, mean-only for >2.
if params.Avg
    for i = 1:nFiles
        avgTraces(:,i) = fs(i).AvgTrace(:);

        % Calculate SD for each condition (time x cells).
        if nFiles <= 2
            SDTraces(:,i) = std(fs(i).Smoothed,0,2,'omitnan');

            % SD requires at least 2 valid cells per time point.
            nValid = sum(isfinite(fs(i).Smoothed),2);
            SDTraces(nValid < 2,i) = NaN;
        end
    end
    results.AvgTraces = avgTraces;
    if nFiles<=2, results.AvgTracesSD = SDTraces; end

    if nFiles >= 1
        figure;
        hold on;

        % Use actual hours instead of frame numbers.
        t = linspace(0,params.Time,size(avgTraces,1))';
        colors = lines(nFiles);

        % Shaded SD bands only for 1-2 conditions.
        if nFiles <= 2
            for i = 1:nFiles
                mu = avgTraces(:,i);
                sd = SDTraces(:,i);

                valid = isfinite(t) & isfinite(mu) & isfinite(sd);
                xv = t(valid);
                muv = mu(valid);
                sdv = sd(valid);

                if numel(xv) >= 2
                    fill([xv; flipud(xv)], ...
                         [muv-sdv; flipud(muv+sdv)], ...
                         colors(i,:), ...
                         'FaceAlpha',0.17, ...
                         'EdgeColor','none', ...
                         'HandleVisibility','off');
                end
            end
        end

        % Plot averages on top of the shading.
        for i = 1:nFiles
            plot(t,avgTraces(:,i), ...
                'Color',colors(i,:), ...
                'LineWidth',3);
        end

        xlabel('Elapsed time (h)')
        ylabel('Signal (AU)')
        legend(results.AnalysisOrder,'Interpreter','none')
        title('Average Traces')
        hold off;
    end
end


% Stats
if isfield(analysisStruct,'stats')
    results.Stats = analysisStruct.stats;
end

% Cluster All
if isfield(analysisStruct,'clusterAll')
    results.ClusterAllConditionsMeans = analysisStruct.clusterAll.means;
    results.ClusterAllIndexes = analysisStruct.clusterAll.idx;
    results.ClusterPercentages = analysisStruct.clusterAll.perc;
end

%New Violin Panel
if isfield(params,'Violins') && params.Violins
    [figViolin, results.FeatureViolinSummary] = Utils.FeatureViolinPanel(fs,results.AnalysisOrder);
    Utils.PlotLogic(params,string(params.Name)+"_FeatureViolinPanel",figViolin);
    writetable(results.FeatureViolinSummary, ...
        fullfile(params.Folder,string(params.Name)+"_FeatureViolinSummary.csv"));
end


%Plain English
Data = fs(1).Smoothed; % Representative trace matrix
txt = Utils.structToPlainEnglish(params, ...
    {analysisStruct.featureStruct.name}, ...
    {analysisStruct.featureStruct.Details}, Data);
results.("ReprodTxt") = txt;

% Save
save(fullfile(params.Folder, params.Name + "_Results.mat"), "results");
disp("SPIFEE Analysis complete")

end