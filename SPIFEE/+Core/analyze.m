function [results, analysisStruct] = analyze(featureStruct, params)
% ANALYZE  Combined analysis, visualization, and saving for SPIFEE.
%
% INPUT
%   featureStruct : one element per condition from Core.extractFeatures
%   params        : GUI / EZMODE settings
%
% OUTPUT
%   results       : final saved results (replaces plot_SaveRez output)
%   analysisStruct: optional intermediate data for development/debugging
%
% DESIGN
%   1. ALL conditions: concatenate data, statistics, combined clustering
%   2. ALL conditions: summaries, plots and reproducibility text
%   3. PER condition: store outputs, condition clustering, heatmaps
%   4. Save results once
%
% Clustering is TRACE-level by default; set params.ClusterLevel="PeakEvent"
% for EVENT-level clustering. The statistics and feature means always use
% ALL peak events, not per-cell averages.

%% 0 -- Setup
if isempty(featureStruct)
    error('SPIFEE:NoData','No conditions were supplied to analyze.');
end

fs = featureStruct;
nFiles = numel(fs);
FeatureNames = ["Height","LocationHours","Width","Prominence", ...
    "Frequency","Integral","Peak#","Trace#","AvgMax", ...
    "AvgMin","Peak over Basal","NumPeaks"];
FeatureUnits = ["signal","h","h","signal","h^-1","signal*h", ...
    "count","ID","signal","signal","dimensionless","count"];

level = params.ClusterLevel;

results = struct;
results.ReleaseVersion = "SPIFEE_dev_2026-11-17";
results.FeatureTimeConvention = "Time from first to last frame, in hours";
results.ClusterLevel = level;
names = string({fs.name});
results.AnalysisOrder = cellstr(names);
results.AnalysisFields = cellstr(string({fs.Fullname}));
if ~isfolder(params.Folder), mkdir(params.Folder); end

%% 1 -- ALL CONDITIONS: build one feature matrix and one trace matrix
% Each column in fullFeats is one PEAK; each column in fullTraces is one CELL.
% These two index systems must never be interchanged.
featCounts  = arrayfun(@(f)size(f.FeatsRaw,2), fs);
traceCounts = arrayfun(@(f)size(f.Smoothed,2), fs);
fullFeats  = [fs.FeatsRaw];
fullTraces = [fs.Smoothed];
eventConditionID = repelem(1:nFiles,featCounts);
traceID = repelem(1:nFiles,traceCounts);
groupLabels = repelem(names,featCounts);

analysisStruct = struct;
analysisStruct.featureStruct = fs;
analysisStruct.fullFeats = fullFeats;
analysisStruct.fullTraces = fullTraces;
analysisStruct.names = names;
analysisStruct.groupLabels = groupLabels;
analysisStruct.traceID = traceID;
analysisStruct.eventConditionID = eventConditionID(:);
analysisStruct.meta.files = {fs.name};
analysisStruct.meta.details = fs;

% StatsSuite uses every peak event, as in the original implementation.
% Caution: repeated peaks from one cell are not statistically independent.
if isfield(params,'Stats') && params.Stats && nFiles > 1 && ~isempty(fullFeats)
    results.Stats = Utils.StatsSuitev2(fullFeats,groupLabels,params);
    analysisStruct.stats = results.Stats;
end

% Clustering across all conditions. 
if isfield(params,'All') && params.All && nFiles > 1
    allParams = params;
    % GUI: ManClustAll is the all-conditions K setting (0 = automatic).
    if isfield(params,'ManClustAll')
        allParams.ManClust = params.ManClustAll;
    end
    if level == "Trace"
        allSummary = vertcat(fs.TraceSummary);  % one table row per trace
        if height(allSummary) ~= size(fullTraces,2)
            error('SPIFEE:TraceAlignment', ...
                'TraceSummary rows must match aggregated trace columns.');
        end
        [perc,idx,means,assignments,extra] = Utils.TraceLevelClustering(allParams,"AllConditions",fullTraces,allSummary,traceID);
    else
        allOriginalIDs = zeros(sum(traceCounts),1);
        pos = 1;
        for j = 1:nFiles
            nj = traceCounts(j);
            allOriginalIDs(pos:pos+nj-1) = fs(j).IDs(:);
            pos = pos + nj;
        end
        traceInfo = struct('Traces',fullTraces,'IDs',allOriginalIDs,'ConditionIDs',traceID(:));
        [perc,idx,means,assignments,extra] = Utils.PeakLevelClustering(allParams,"AllConditions",fullFeats,FeatureNames,eventConditionID,traceInfo);
    end
    analysisStruct.clusterAll = struct('perc',perc,'idx',idx,'means',means,'assignments',assignments,'extra',extra);
    results.ClusterAllConditionsMeans = means;
    results.ClusterAllIndexes = idx;
    results.ClusterPercentages = perc;
    results.ClusterAllAssignments = assignments;
    %percentages table
    results.ClusterPercentagesTable = array2table(perc,'RowNames', cellstr(names),'VariableNames', compose("%% Cluster %d", 1:size(perc,2)));
    
    results.ClusterAllAssignments = assignments; % previously discarded
    results.ClusterAllExtra = extra;
end

%ALL CONDITIONS: first peaks, averages, violin panel, text
if isfield(params,'FirstPeak') && params.FirstPeak
    firstPeakMeans = NaN(numel(FeatureNames),nFiles);
    for i = 1:nFiles
        x = fs(i).FeatsRaw;
        if ~isempty(x)
            isFirst = x(7,:) == 1; % Peak# from the feature-row convention
            if any(isFirst)
                firstPeakMeans(:,i) = mean(x(:,isFirst),2,'omitnan');
            end
        end
    end
    T = array2table(firstPeakMeans,'RowNames',cellstr(FeatureNames), ...
        'VariableNames',cellstr(matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(names))));
    T(7:12,:) = [];  % feature rows 1-6, same as legacy output
    results.FirstPeakMeans = T;
end

%Averages
if isfield(params,'Avg') && params.Avg
    traceLen = size(fs(1).Smoothed,1);
    avgTraces = NaN(traceLen,nFiles);
    if nFiles <= 2
        sdTraces = NaN(traceLen,nFiles);
    end
    for i = 1:nFiles
        if size(fs(i).Smoothed,1) ~= traceLen
            error('SPIFEE:TimeAlignment','All conditions must share a time grid for AvgTraces.');
        end
        if ~isempty(fs(i).AvgTrace)
            avgTraces(:,i) = fs(i).AvgTrace(:);
        else
            avgTraces(:,i) = mean(fs(i).Smoothed,2,'omitnan');
        end
        if nFiles <= 2
            sdTraces(:,i) = std(fs(i).Smoothed,0,2,'omitnan');
            sdTraces(sum(isfinite(fs(i).Smoothed),2)<2,i) = NaN;
        end
    end
    results.AvgTraces = avgTraces;
    if nFiles <= 2
        results.AvgTracesSD = sdTraces;
    end

    % Draw SD shading for <=2 conditions and mean-only lines for >2.
    t = linspace(0,params.Time,traceLen)';
    colors = lines(nFiles);
    fig = figure('Name','SPIFEE Average Traces'); hold on;
    if nFiles <= 2
        for i = 1:nFiles
            mu = avgTraces(:,i); sd = sdTraces(:,i);
            good = isfinite(t) & isfinite(mu) & isfinite(sd);
            if nnz(good) >= 2
                x = t(good); y = mu(good); s = sd(good);
                fill([x;flipud(x)],[y-s;flipud(y+s)],colors(i,:), ...
                    'FaceAlpha',0.17,'EdgeColor','none', ...
                    'HandleVisibility','off');
            end
        end
    end
    for i = 1:nFiles
        plot(t,avgTraces(:,i),'Color',colors(i,:),'LineWidth',3);
    end
    xlabel('Elapsed time (h)'); ylabel('Signal (AU)');
    legend(results.AnalysisOrder,'Interpreter','none');
    title('Average Traces'); hold off;
    Utils.PlotLogic(params,string(params.Name)+"_Averages",fig)

    % Legacy plot_SaveRez displayed this figure without explicitly saving it.
end

%Violins
if isfield(params,'Violins') && params.Violins
    [figViolin,results.FeatureViolinSummary] = ...
        Utils.FeatureViolinPanel(fs,results.AnalysisOrder);
    Utils.PlotLogic(params,string(params.Name)+"_FeatureViolinPanel",figViolin);
    writetable(results.FeatureViolinSummary, ...
        fullfile(params.Folder,string(params.Name)+"_FeatureViolinSummary.csv"));
end

results.ReprodTxt = Utils.structToPlainEnglish(params,{fs.name},{fs.Details},fs(1).Smoothed);


%% 3 -- PER CONDITION: outputs, clustering, and heatmaps
for i = 1:nFiles
    f = fs(i);
    name = char(string(f.Fullname)); % original SPIFEE results field

    % Keep all upstream tables and matrices: no loss of provenance or QC.
    results.(name).Features = f.Features;
    results.(name).PeakSampleIndices = f.PeakSampleIndices;
    nTime = size(f.Smoothed,1);
    if nTime > 1
        results.(name).SampleTimeHours = linspace(0,params.Time,nTime)';
    else
        results.(name).SampleTimeHours = zeros(nTime,1);
    end
    results.(name).FeatureUnits = table(FeatureNames(:),FeatureUnits(:),'VariableNames',{'Feature','Unit'});
    results.(name).FullFiltTraces = f.Filtered;
    results.(name).SmoothedTraces = f.Smoothed;
    results.(name).TracesUsedID = f.IDs;
    results.(name).DataProcessing_Info = f.DataProcessing_Info;
    results.(name).TraceQC = f.TraceQC;
    results.(name).ThresholdsByTrace = f.ThresholdsByTrace;
    results.(name).PeakEvents = f.PeakEvents;
    results.(name).TraceSummary = f.TraceSummary;
    results.(name).TracesWithPeaks = f.TracesWithPeaks;
    results.(name).TracesWithoutPeaks = f.TracesWithoutPeaks;
    results.(name).PeakParameters = f.Details;

    % Means are calculated upstream from ALL detected peak observations.
    if ~isempty(f.Means)
        rowNames = f.Features.Properties.RowNames;
        T = array2table(f.Means(:),'RowNames',rowNames,'VariableNames',{'Averages'});
        T([2,7:12],:) = [];  % hide timing/bookkeeping, as before
        results.(name).Means = T;
    end
    if ~isempty(f.AvgTrace)
        results.(name).AvgTrace = f.AvgTrace;
    end

    if isfield(params,'Heats') && params.Heats
        Utils.TraceHeatmap(f.Filtered,f.name,params);
    end


    if params.Clusters == 1 && params.Cond == 1
        % Evaluation-only runs calculate K without drawing cluster figures.
        clusterParams = params;
        if level == "Trace"
            [perc,idx,means,assignments,extra] = Utils.TraceLevelClustering(clusterParams,f.name,f.Filtered,f.TraceSummary,ones(1,traceCounts(i)));
        else
            %PEak level clusterin
            traceInfo = struct('Traces',f.Smoothed,'IDs',f.IDs(:),'ConditionIDs',ones(traceCounts(i),1));
            [perc,idx,means,assignments,extra] = Utils.PeakLevelClustering(clusterParams,f.name,f.FeatsRaw,FeatureNames,ones(1,featCounts(i)),traceInfo);        
        end
            results.(name).SoloPercents = perc;
            results.(name).SoloClustIDX = idx;
            results.(name).SoloClustMeans = means;
            results.(name).SoloClustAssignments = assignments;
            results.(name).SoloClustExtra = extra;
            results.(name).ClustEvaluation = extra.Criterion;

    end
end


%% 4 -- Save results once
save(fullfile(params.Folder,string(params.Name)+"_Results.mat"),'results');
disp('SPIFEE Analysis complete');
end
