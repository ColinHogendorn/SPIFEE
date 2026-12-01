% PeakLevelClustering  
% ----------------------------------------------------------------------
% K-means of individual detected peak events
%
% INPUT
%   feats         : feature x peak matrix
%   FeatureNames  : feature row names in same order as feats
%   conditionIDs  : condition number per PEAK (optional, defaults to one)
%   traceInfo     : struct for linking peak assignments to traces:.Trace,.IDs.ConditionIDs
%            
% OUTPUT
%   perc          : condition x cluster % of valid peak events
%   idx           : cluster for each original peak column
%   means         : table of raw feature means for every peak cluster
%   assignments   : one row per peak
%   extra         : selected feature names, scaled cluster centers, K, etc.
%
% Bookkeeping rows Peak#/Trace#/NumPeaks are NOT used as clustering inputs.
% Default features: Height, LocationHours, Width, Prominence, Frequency,
%


function [perc, idx, means, assignments, extra] = PeakLevelClustering(params, conditionName, feats, FeatureNames, conditionIDs, traceInfo)
if nargin < 6, traceInfo = []; end

%% 1 Select feat
[nRows,nEvents] = size(feats);
if nargin < 5 || isempty(conditionIDs), conditionIDs = ones(1,nEvents); end
conditionIDs = conditionIDs(:);
if numel(conditionIDs) ~= nEvents
    error('SPIFEE:PeakIDs','One condition ID is required for every peak.');
end
FeatureNames = string(FeatureNames(:));
if numel(FeatureNames) ~= nRows
    error('SPIFEE:FeatureNames','FeatureNames must align with FeatsRaw rows.');
end

% Event bookkeeping is exported for reference
peakNumbers = NaN(nEvents,1);
traceNumbers = NaN(nEvents,1);
p = find(strcmpi(FeatureNames,"Peak#"),1);
t = find(strcmpi(FeatureNames,"Trace#"),1);
if ~isempty(p), peakNumbers = double(feats(p,:))'; end
if ~isempty(t), traceNumbers = double(feats(t,:))'; end

idx = NaN(nEvents,1);
%Create assignment table
assignments = table((1:nEvents)',conditionIDs,traceNumbers,peakNumbers,idx, ...
    'VariableNames',{'EventColumn','ConditionID','TraceFeatureID','PeakNumber','Cluster'});
groups = unique(conditionIDs,'stable');
perc = zeros(numel(groups),0);
means = table;
%Extra info we will figure out
extra = struct('Level',"PeakEvent",'K',0,'ConditionIDs',groups, ...
    'FeaturesUsed',strings(0,1),'ExcludedColumns',[], ...
    'ExcludedFeatures',strings(0,1),'ScaledCenters',[], ...
    'Criterion',[],'Evaluations',struct(), ...
    'ScatterFeatures',strings(0,1),'FeatureSeparation',table(), ...
    'ScatterExcludedEvents',0,'TraceComposition',table(), ...
    'UnmatchedTraceEvents',zeros(0,1));
if nEvents == 0, return; end

%TO do implement a new way to change it. PeakClusterFeatures is not
%implemented uet.
selected = ["Height","LocationHours","Width","Prominence","Frequency","Integral"];
if isfield(params,'PeakClusterFeatures') && ~isempty(params.PeakClusterFeatures)
    selected = string(params.PeakClusterFeatures);
    selected = selected(:);
end
rows = zeros(1,numel(selected));
for i = 1:numel(selected)
    match = find(strcmpi(FeatureNames,selected(i)),1);
    if isempty(match)
        error('SPIFEE:PeakFeature','No feature row named %s.',char(selected(i)));
    end
    rows(i) = match;
end
if numel(unique(rows)) ~= numel(rows)
    error('SPIFEE:PeakFeature','Duplicate peak clustering features selected.');
end
if any(ismember(FeatureNames(rows),["Peak#","Trace#","NumPeaks"]))
    error('SPIFEE:PeakFeature','Peak#/Trace#/NumPeaks are bookkeeping, not clustering features.');
end

Xraw = double(feats(rows,:))'; % one row per peak

% Events missing ALL selected features cannot be clustered.
valid = any(isfinite(Xraw),2);
extra.ExcludedColumns = find(~valid);
Xraw = Xraw(valid,:);
if isempty(Xraw), return; end

% Drop features containing no information
keep = false(1,size(Xraw,2));
for j = 1:size(Xraw,2)
    v = Xraw(:,j);
    finiteVals = v(isfinite(v));
    if ~isempty(finiteVals)
        v(~isfinite(v)) = median(finiteVals);
        Xraw(:,j) = v;
        keep(j) = std(v)>0;
    end
end
extra.ExcludedFeatures = selected(~keep);
selected = selected(keep);
Xraw = Xraw(:,keep);
extra.FeaturesUsed = selected(:);
evaluations = struct;
runEval = isfield(params,'Eval') && params.Eval;
if isempty(Xraw)
    % All peaks look identical on the chosen features: one cluster only.
    labels = ones(nnz(valid),1);
    K = 1;
    criterion = [];
    X = zeros(nnz(valid),1);
else
    % Peak features have DIFFERENT UNITS; z-score each selected feature.
    mu = mean(Xraw,1);
    sd = std(Xraw,0,1);
    X = (Xraw-mu)./sd;

    %% 2 Choose number of clusters / k-means
    kManual = 0;
    if isfield(params,'ManClust') && ~isempty(params.ManClust)
        kManual = str2double(string(params.ManClust));
    end
    if ~isfinite(kManual) || kManual<1, kManual = 0; end

    score = "CalinskiHarabasz";
    if isfield(params,'Score') && ~isempty(params.Score)
        score = string(params.Score);
    end
    names = ["Silhouette","Gap","CalinskiHarabasz","DaviesBouldin"];
    match = find(strcmpi(score,names),1);
    if isempty(match)
        error('SPIFEE:ClusterScore','Unsupported score: %s',char(score));
    end
    score = names(match);

    %TO Do implement clusterDistance
    distance = 'sqeuclidean';
    if isfield(params,'ClusterDistance') && ~isempty(params.ClusterDistance)
        distance = char(string(params.ClusterDistance));
    end

    %RNG Control
    oldRng = rng;
    resetRng = onCleanup(@()rng(oldRng)); %#ok<NASGU>
    seed = 1;
    if isfield(params,'ClusterSeed') && ~isempty(params.ClusterSeed)
        seed = params.ClusterSeed;
    end
    rng(seed);

    nUnique = size(unique(X,'rows'),1);
    maxK = min([8,size(X,1),nUnique]);
    nValid = size(X,1);
    % When Eval is enabled, compute ALL FOUR criteria on the same clustering
    % matrix. Otherwise compute only the selected score if automatic K is used.
    criteriaNames = ["CalinskiHarabasz","DaviesBouldin","Gap","Silhouette"];
    evaluations = struct;
    runEval = isfield(params,'Eval') && params.Eval;
    criterion = [];
    if maxK >= 2 && (kManual == 0 || runEval)
        clusterFun = @(Y,k)kmeans(Y,k,'Distance',distance, ...
            'Replicates',5,'Start','plus','MaxIter',300);

        % K=1 is not defined for several scores; use 2:6 where feasible.
        % Also require at least one more observation than the largest K.
        evalMaxK = min([6,maxK,nValid-1]);
        if evalMaxK >= 2
            kList = 2:evalMaxK;
            if runEval
                for c = 1:numel(criteriaNames)
                    metric = criteriaNames(c);
                    try
                        rng(seed); % same random start for each criterion
                        obj = evalclusters(X,clusterFun,char(metric),'KList',kList);
                    catch ME
                        warning('SPIFEE:ClusterEval', ...
                            '%s K evaluation failed: %s',char(metric),ME.message);
                        obj = [];
                    end
                    evaluations.(char(metric)) = obj;
                end
                criterion = evaluations.(char(score));
            else
                try
                    rng(seed);
                    criterion = evalclusters(X,clusterFun,char(score),'KList',kList);
                catch ME
                    warning('SPIFEE:ClusterEval','K evaluation failed: %s',ME.message);
                end
            end
        end
    end
    if maxK < 2
        K = 1;
    elseif kManual >= 2
        K = min(round(kManual),maxK);
    elseif ~isempty(criterion)
        K = criterion.OptimalK;
    else
        K = min(3,maxK);
    end
    if K==1
        labels = ones(size(X,1),1);
    else
        %Actually cluster
       % rng(seed); % independent of how many scores were evaluated
        [labels,~] = kmeans(X,K,'Distance',distance, ...
            'Replicates',5,'Start','plus','MaxIter',300, ...
            'EmptyAction','singleton');
    end
end

idx(valid) = labels;
assignments.Cluster = idx;
% Original event times permit sorting a trace's cluster sequence later.
timeRow = find(strcmpi(FeatureNames,"LocationHours"),1);
if ~isempty(timeRow)
    assignments.PeakTimeHours = double(feats(timeRow,:))';
else
    assignments.PeakTimeHours = NaN(nEvents,1);
end
extra.K = K;
extra.Criterion = criterion;
extra.Evaluations = evaluations;

%% 3  Cluster composition and mean properties of peaks
perc = zeros(numel(groups),K);
for i = 1:numel(groups)
    use = conditionIDs==groups(i) & isfinite(idx);
    if any(use)
        perc(i,:) = 100*histcounts(idx(use),0.5:1:(K+0.5))/nnz(use);
    end
end
counts = histcounts(idx(isfinite(idx)),0.5:1:(K+0.5));
means = table((1:K)',counts(:), 'VariableNames',{'Cluster','NPeakEvents'});

% Report unscaled means of the six core physical features.
% Do not use per-cell aggregation.
reportRows = 1:min(6,nRows);
for j = reportRows
    nm = matlab.lang.makeValidName(char(FeatureNames(j)));
    a = NaN(K,1);
    for k = 1:K
        a(k) = mean(double(feats(j,idx==k)),'omitnan');
    end
    means.(nm) = a;
end

% Heatmap of cluster-center averages on a common z-score scale for plotting.
centerZ = NaN(K,size(X,2));
for k = 1:K
    centerZ(k,:) = mean(X(labels==k,:),1,'omitnan');
end
extra.ScaledCenters = centerZ;
extra.ClusterCounts = counts;

%% 3a Choose axes based on separation of the FITTED clusters.
% R^2 = between-cluster SS / total SS in the z-scored feature matrix.
% Does NOT refit k-means, change labels, or remove any event.
if ~isempty(selected)
    rSquared = zeros(numel(selected),1);
    for j = 1:numel(selected)
        grand = mean(X(:,j));
        ssTotal = sum((X(:,j)-grand).^2);
        ssBetween = 0;
        for k = 1:K
            members = labels == k;
            if any(members)
                ssBetween = ssBetween + nnz(members) * ...
                    (mean(X(members,j))-grand)^2;
            end
        end
        if ssTotal > 0
            rSquared(j) = min(1,max(0,ssBetween/ssTotal));
        end
    end
    % Stable order breaks ties using the user's feature selection order.
    selected = selected(:);
    [~,ranked] = sort(rSquared,'descend');
    extra.FeatureSeparation = table(selected(ranked),rSquared(ranked), ...
        'VariableNames',{'Feature','ClusterSeparationR2'});
    extra.ScatterFeatures = selected(ranked(1:min(2,numel(ranked))));
end

% User can override axes without changing which features enter k-means.
if isfield(params,'PeakScatterFeatures') && ~isempty(params.PeakScatterFeatures)
    manual = string(params.PeakScatterFeatures(:));
    if numel(manual) ~= 2
        error('SPIFEE:ScatterFeatures','PeakScatterFeatures must name exactly two features.');
    end
    manual(strcmpi(manual,"Location")) = "LocationHours";
    for j = 1:2
        matched = find(strcmpi(FeatureNames,manual(j)),1);
        if isempty(matched) || ismember(FeatureNames(matched),["Peak#","Trace#","NumPeaks"])
            error('SPIFEE:ScatterFeatures','Invalid scatter feature: %s',manual(j));
        end
        manual(j) = FeatureNames(matched);
    end
    if manual(1) == manual(2)
        error('SPIFEE:ScatterFeatures','Scatter axes must be different features.');
    end
    extra.ScatterFeatures = manual;
end

%% 3b Map each peak to its original trace (optional traceInfo input).
if ~isempty(traceInfo)
    [assignments,extra.TraceComposition,extra.UnmatchedTraceEvents] = ...
        localLinkTraces(assignments,traceInfo,K);
    if ~isempty(extra.UnmatchedTraceEvents)
        warning('SPIFEE:UnmatchedPeakTraces', ...
            '%d peak events could not be matched to a trace by condition and source ID.', ...
            numel(extra.UnmatchedTraceEvents));
    end
end

%% Visualizations
showClusters = true;

%Z score plot
if isfield(params,'PlotClusters'), showClusters = logical(params.PlotClusters); end
if showClusters && ~isempty(selected)
    fig = figure('Name',char(string(conditionName)+" Peak Clusters"));
    imagesc(centerZ); colorbar;
    xlabel('Peak feature'); ylabel('Peak cluster');
    xticks(1:numel(selected)); xticklabels(selected);
    yticks(1:K);
    title(string(conditionName)+" - Mean event-feature z-scores", 'Interpreter','none');
    Utils.PlotLogic(params,string(conditionName)+"_PeakClusters",fig);
end

% This scatter uses original, unscaled measurements for readable axes;
% clusters were assigned using ALL chosen z-scored features above.
if showClusters && ~isempty(extra.ScatterFeatures)
    [fig,nExcluded] = localPeakScatter( ...
        feats,FeatureNames,idx,extra.ScatterFeatures,conditionName,K);
    extra.ScatterExcludedEvents = nExcluded;
    Utils.PlotLogic(params,string(conditionName)+"_PeakScatter",fig);
end

%Peak composition bar plot
if showClusters && numel(groups)>1
    fig = figure('Name',char(string(conditionName)+" Peak Composition"));
    bar(perc,'stacked');
    xlabel('Condition ID'); ylabel('Fraction of valid peaks (%)');
    set(gca,'XTick',1:numel(groups),'XTickLabel',string(groups));
    legend(arrayfun(@(k)sprintf('Cluster %d (n=%d)',k,counts(k)), ...
        1:K,'UniformOutput',false),'Location','best');
    title('Peak-event cluster composition');

    Utils.PlotLogic(params,string(conditionName)+"_PeakComposition",fig);
end

% Every original trace has its own cluster-count row, even if zero peaks.
if showClusters && ~isempty(traceInfo)
    showComposition = true;
    if isfield(params,'PeakTraceComposition')
        showComposition = logical(params.PeakTraceComposition);
    end
    if showComposition && ~isempty(extra.TraceComposition)
        fig = localTraceCompositionPlot(extra.TraceComposition,K,conditionName);
        Utils.PlotLogic(params,string(conditionName)+"_PeakTraceComposition",fig);
    end
    showTraces = true;
    if isfield(params,'PeakTracePlot')
        showTraces = logical(params.PeakTracePlot);
    end
    if showTraces && ~isempty(extra.TraceComposition)
        if any(isfinite(assignments.TraceColumn) & isfinite(idx))
            fig = localTraceExamples(traceInfo,assignments,extra.TraceComposition,K,params,conditionName);
                Utils.PlotLogic(params,string(conditionName)+"_PeakTraceExamples",fig);
        end
    end
end

% 4 Panel Clust Eval
if runEval
    criteriaNames = ["CalinskiHarabasz","DaviesBouldin","Gap","Silhouette"];
    fig = figure('Name',char(string(conditionName)+" Peak K Evaluation"));
    panel = tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
    title(panel,string(conditionName)+" - Peak-event clustering K evaluation", ...
        'Interpreter','none');
    colors = lines(numel(criteriaNames));

    for c = 1:numel(criteriaNames)
        nexttile;
        metric = criteriaNames(c);
        if isfield(evaluations,char(metric)) && ...
                ~isempty(evaluations.(char(metric)))
            ev = evaluations.(char(metric));
            plot(ev.InspectedK,ev.CriterionValues,'-o', ...
                'Color',colors(c,:),'LineWidth',1.5);
            xline(ev.OptimalK,'--',sprintf('Optimal K = %d',ev.OptimalK), ...
                'LabelVerticalAlignment','middle');
            xlabel('Number of clusters (K)');
            ylabel(char(metric),'Interpreter','none');
            xticks(ev.InspectedK);
        else
            text(0.5,0.5,'Not enough data / evaluation failed', ...
                'Units','normalized','HorizontalAlignment','center');
            axis off;
        end
        title(metric,'Interpreter','none');
    end
    Utils.PlotLogic(params,string(conditionName)+"_PeakKEvaluation",fig);
end
end


function [fig,nExcluded] = localPeakScatter(feats,featureNames,idx,axesNames,conditionName,K)
% Scatter in original feature units
nEvents = size(feats,2);
n = numel(axesNames);

if n == 2
    xRow = find(strcmpi(featureNames,axesNames(1)),1);
    yRow = find(strcmpi(featureNames,axesNames(2)),1);
    x = double(feats(xRow,:))';
    y = double(feats(yRow,:))';
    xL = localAxisLabel(axesNames(1));
    yL = localAxisLabel(axesNames(2));
else
    x = (1:nEvents)';
    yRow = find(strcmpi(featureNames,axesNames(1)),1);
    y = double(feats(yRow,:))';
    xL = 'Peak event column';
    yL = localAxisLabel(axesNames(1));
end

canPlot = isfinite(idx) & isfinite(x) & isfinite(y);
nExcluded = nnz(isfinite(idx) & ~canPlot);
colors = lines(K);
fig = figure('Name',char(string(conditionName)+" Peak Scatter"));
hold on;
for k = 1:K
    use = canPlot & idx==k;
    scatter(x(use),y(use),24,colors(k,:),'filled', ...
        'MarkerFaceAlpha',0.65, ...
        'DisplayName',sprintf('Cluster %d (n=%d)',k,nnz(use)));
end
hold off;
%
xlabel(xL); ylabel(yL);
title(string(conditionName)+" - Peak-event clusters (selected axes)", 'Interpreter','none');
legend('Location','bestoutside','Interpreter','none');
if nExcluded>0
    subtitle(sprintf('%d clustered peak(s) omitted: missing scatter coordinate(s)',nExcluded));
end
end

function label = localAxisLabel(feature)
switch lower(char(feature))
    case 'locationhours'
        label = 'Peak location (h)';
    case 'width'
        label = 'Peak width (h)';
    case 'integral'
        label = 'Peak integral (signal*h)';
    case 'frequency'
        label = 'Peak frequency (h^{-1})';
    case {'height','prominence'}
        label = sprintf('Peak %s (signal)',lower(char(feature)));
    otherwise
        label = char(feature);
end
end

function [A,T,unmatched] = localLinkTraces(A,traceInfo,K)
% Utils.Feat stores original idx(i) in FeatsRaw's Trace# row.
% A cell ID may recur in different conditions: use the PAIR as the key.
required = {'Traces','IDs','ConditionIDs'};
for j=1:numel(required)
    if ~isfield(traceInfo,required{j})
        error('SPIFEE:TraceInfo','traceInfo.%s is required.',required{j});
    end
end
Y = traceInfo.Traces;
IDs = double(traceInfo.IDs(:));
conditions = double(traceInfo.ConditionIDs(:));
nTraces = size(Y,2);
if numel(IDs)~=nTraces || numel(conditions)~=nTraces
    error('SPIFEE:TraceInfo','Traces columns, IDs and ConditionIDs must align.');
end
if any(~isfinite(IDs)) || any(~isfinite(conditions))
    error('SPIFEE:TraceInfo','Trace IDs and condition IDs must be finite.');
end
pair = [conditions,IDs];
if size(unique(pair,'rows'),1) ~= nTraces
    error('SPIFEE:TraceInfo','Duplicate condition/source trace ID combinations.');
end

A.TraceColumn = NaN(height(A),1);
for g = unique(A.ConditionID(:))'
    eventRows = find(A.ConditionID==g & isfinite(A.TraceFeatureID));
    traceCols = find(conditions==g);
    if isempty(traceCols), continue; end
    [matched,loc] = ismember(A.TraceFeatureID(eventRows),IDs(traceCols));
    A.TraceColumn(eventRows(matched)) = traceCols(loc(matched));
end
unmatched = find(isfinite(A.Cluster) & ~isfinite(A.TraceColumn));

T = table((1:nTraces)',conditions,IDs,zeros(nTraces,1), ...
    zeros(nTraces,1),zeros(nTraces,1), ...
    'VariableNames',{'TraceColumn','ConditionID','OriginalTraceID', ...
                     'NDetectedPeaks','NClusteredPeaks','NDistinctClusters'});
T.PeakClusterSequence = strings(nTraces,1); % chronological cluster IDs
for k = 1:K
    T.(sprintf('NCluster%d',k)) = zeros(nTraces,1);
    T.(sprintf('PctCluster%d',k)) = NaN(nTraces,1);
end
for c = 1:nTraces
    ev = A.TraceColumn==c;
    T.NDetectedPeaks(c) = nnz(ev);
    good = ev & isfinite(A.Cluster);
    T.NClusteredPeaks(c) = nnz(good);
    if T.NClusteredPeaks(c)>0
        for k = 1:K
            nk = nnz(A.Cluster(good)==k);
            nVar = sprintf('NCluster%d',k);
            pVar = sprintf('PctCluster%d',k);
            T{c,nVar} = nk;
            T{c,pVar} = 100*nk/T.NClusteredPeaks(c);
        end
        clusterCounts = zeros(1,K);
        for k=1:K, clusterCounts(k) = T{c,sprintf('NCluster%d',k)}; end
        T.NDistinctClusters(c) = nnz(clusterCounts>0);
        evRows = find(good);
        [~,chronological] = sort(A.PeakTimeHours(evRows));
        T.PeakClusterSequence(c) = strjoin( ...
            string(A.Cluster(evRows(chronological))),"-");
    end
end
end

function fig = localTraceCompositionPlot(T,K,conditionName)
% Each row is a source trace; this does NOT assign one cluster to the cell.
A = NaN(height(T),K);
for k=1:K
    A(:,k) = T.(sprintf('PctCluster%d',k));
end
% Put most heterogeneous traces at the top, grouped by condition.
[~,order] = sortrows([T.ConditionID,-T.NDistinctClusters, ...
                      -T.NClusteredPeaks,T.OriginalTraceID]);
A = A(order,:);
fig = figure('Name',char(string(conditionName)+" Peak Composition By Trace"));
imagesc(A,[0 100]); colorbar;
colormap(parula);
xlabel('Peak cluster'); ylabel('Trace (sorted within condition)');
xticks(1:K);
xticklabels(compose('Cluster %d',1:K));
if height(T) <= 25
    yticks(1:height(T));
    yticklabels("C"+string(T.ConditionID(order))+": ID "+string(T.OriginalTraceID(order)));
else
    ticks = unique(round(linspace(1,height(T),min(12,height(T)))));
    yticks(ticks);
    yticklabels("C"+string(T.ConditionID(order(ticks))) ...
        +": ID "+string(T.OriginalTraceID(order(ticks))));
end
title(string(conditionName)+" - Peak cluster % per trace",'Interpreter','none');
subtitle('Each row retains all peak events; missing rows indicate zero assigned peaks');
end

function fig = localTraceExamples(traceInfo,A,T,K,params,conditionName)
% Select traces that display mixed peak phenotypes; show each peak in time.
fig = [];
eligible = T.NClusteredPeaks>0;
if ~any(eligible), return; end
nMax = 12;
if isfield(params,'PeakTraceExamples') && ~isempty(params.PeakTraceExamples)
    nMax = double(params.PeakTraceExamples);
end
if isnan(nMax) || nMax<1, return; end
nMax = min(height(T),floor(nMax));
mode = "Mixed";
if isfield(params,'PeakTraceSelection') && ~isempty(params.PeakTraceSelection)
    mode = string(params.PeakTraceSelection);
end
candidate = find(eligible);
if strcmpi(mode,'First')
    chosen = candidate(1:min(nMax,numel(candidate)));
else
    [~,ord] = sortrows([-T.NDistinctClusters(candidate), ...
                        -T.NClusteredPeaks(candidate),candidate]);
    chosen = candidate(ord(1:min(nMax,numel(candidate))));
end
if isempty(chosen), return; end
Y = traceInfo.Traces;
t = linspace(0,params.Time,size(Y,1))';
colors = lines(K);
fig = figure('Name',char(string(conditionName)+" Traces By Peak Cluster"));
nColumns = min(3,numel(chosen));
panel = tiledlayout(ceil(numel(chosen)/nColumns),nColumns, 'TileSpacing','compact','Padding','compact');
title(panel,string(conditionName)+" - Traces colored by peak-event cluster", 'Interpreter','none');
for j=1:numel(chosen)
    c = chosen(j);
    ax = nexttile;
    plot(ax,t,Y(:,c),'Color',[.45 .45 .45],'LineWidth',1.3);
    hold(ax,'on');
    for k = 1:K
        ev = A.TraceColumn==c & A.Cluster==k & isfinite(A.PeakTimeHours);
        times = A.PeakTimeHours(ev);
        if isempty(times), continue; end
        % Marker y comes from this displayed trace.
        vals = interp1(t,Y(:,c),times,'linear',NaN);
        scatter(ax,times,vals,35,colors(k,:),'filled');
    end
    hold(ax,'off');
    title(ax,sprintf('C%d ID %g | %d peaks, %d clusters', ...
        T.ConditionID(c),T.OriginalTraceID(c), ...
        T.NClusteredPeaks(c),T.NDistinctClusters(c)), ...
        'Interpreter','none','FontSize',9);
    xlabel(ax,'Time (h)');
    ylabel(ax,'Signal');
end
% Create color key on one axes (markers for the legend are not observations).
ax = nexttile(1);
h = gobjects(K,1);
hold(ax,'on');
for k=1:K
    h(k) = scatter(ax,NaN,NaN,35,colors(k,:),'filled');
end
hold(ax,'off');
legend(ax,h,compose('Cluster %d',1:K),'Location','bestoutside');
end
