% TraceLevelClustering
%----------------------------------------------------------------------------------
% K-means clustering of complete cell trajectories.
% Input
%   traces        : time x cell matrix (Filtered or Smoothed)
%   traceSummary  : one row per cell
%   conditionIDs  : condition number per cell
%
% Output
%   perc          : condition x cluster matrix of percentages
%   idx           : cluster number for each original trace column; NaN if invalid
%   means         : table of mean trace summ features, grouped by cluster
%   assignments   : one row per original trace column with condition/cluster
%   extra         : trace curves, group labels, K, and diagnostics

function [perc, idx, means, assignments, extra] = TraceLevelClustering(params, conditionName, traces, traceSummary, conditionIDs)

%Prepare one observation per cell
[nTime,nTraces] = size(traces);
idx = NaN(nTraces,1);
groups = unique(conditionIDs,'stable');
assignments = table((1:nTraces)',conditionIDs(:),idx(:), ...
    'VariableNames',{'TraceColumn','ConditionID','Cluster'});perc = zeros(numel(groups),0);
means = table;
extra = struct('Level',"Trace",'K',0,'ConditionIDs',groups, ...
    'ClusterMeanTraces',[],'ClusterTraceSD',[], ...
    'ExcludedColumns',[],'Scale',"None",'Criterion',[], ...
    'Evaluations',struct);

%if nTraces == 0 || nTime == 0, return; end

% K-means cannot accept NaNs. Interpolate remaining gaps 
X = double(traces');  % nCells x nTimePoints
X = fillmissing(X,'linear',2,'EndValues','nearest');
valid = all(isfinite(X),2);
extra.ExcludedColumns = find(~valid);
X = X(valid,:);
if isempty(X), return; end

%Todo additional cluster scaling>

% Pick K and perform
% Honor GUI's manual cluster setting if supplied; otherwise use Score.
kManual = 0;
if isfield(params,'ManClust') && ~isempty(params.ManClust)
    kManual = str2double(string(params.ManClust));
end

score = "CalinskiHarabasz";
if isfield(params,'Score') && ~isempty(params.Score)
    score = string(params.Score);
end
names = ["Silhouette","Gap","CalinskiHarabasz","DaviesBouldin"];
match = find(strcmpi(score,names),1);
score = names(match);
distance = 'sqeuclidean';

%RNG Control
oldRng = rng;
resetRng = onCleanup(@()rng(oldRng)); %#ok<NASGU>
seed = 1;
if isfield(params,'ClusterSeed') && ~isempty(params.ClusterSeed)
    seed = params.ClusterSeed;
end
rng(seed);

%TO do implement new distances?
% if isfield(params,'ClusterDistance') && ~isempty(params.ClusterDistance)
%     distance = char(string(params.ClusterDistance));
% end

% The number of observations, not just columns, limits usable K.
nUnique = size(unique(X,'rows'),1);
nValid = size(X,1);
maxK = min([8,nValid,nUnique]);

% When Eval is enabled, compute ALL FOUR criteria on the same clustering
% matrix. Otherwise compute only the selected score if automatic K is used.
criteriaNames = ["CalinskiHarabasz","DaviesBouldin","Gap","Silhouette"];
evaluations = struct;
criterion = [];
runEval = params.Eval == 1;
if maxK >= 2 && (kManual == 0 || runEval)
    clusterFun = @(Y,k)kmeans(Y,k,'Distance',distance, 'Replicates',5,'Start','plus','MaxIter',300);

    % K=1 is not defined for several scores; use 2:6 where feasible.
    % Also require at least one more observation than the largest K.
    evalMaxK = min([6,maxK,nValid-1]);
    if evalMaxK >= 2
        kList = 2:evalMaxK;
        if params.Eval == 1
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

%Select K
if maxK < 2
    K = 1;
elseif kManual >= 2
    K = min(round(kManual),maxK);
elseif ~isempty(criterion)
    K = criterion.OptimalK;
else
    K = min(3,maxK);  % documented fallback when score cannot be computed
end
extra.K = K;
extra.Criterion = criterion;
extra.Evaluations = evaluations;

if K == 1
    labels = ones(nValid,1);
else
    rng(seed); % final fit is independent of how many criteria were evaluated
    [labels,~] = kmeans(X,K,'Distance',distance, ...
        'Replicates',5,'Start','plus','MaxIter',300, ...
        'EmptyAction','singleton');
end
idx(valid) = labels;
assignments.Cluster = idx;

%% 3 Cluster percentages and trace-summary means
perc = zeros(numel(groups),K);
conditionIDs = conditionIDs(:);
idx = idx(:);
for i = 1:numel(groups)
    use = conditionIDs==groups(i) & isfinite(idx);
    if any(use)
        perc(i,:) = 100*histcounts(idx(use),0.5:1:(K+0.5))/nnz(use);
    end
end

% Mean waveforms for visualization: these remain in original signal units.
traceMeans = NaN(nTime,K);
traceSD = NaN(nTime,K);
for k = 1:K
    x = double(traces(:,idx==k));
    traceMeans(:,k) = mean(x,2,'omitnan');
    traceSD(:,k) = std(x,0,2,'omitnan');
end
extra.ClusterMeanTraces = traceMeans;
extra.ClusterTraceSD = traceSD;
extra.ClusterCounts = histcounts(idx(isfinite(idx)),0.5:1:(K+0.5));

% One row per cluster
means = table((1:K)',extra.ClusterCounts(:),'VariableNames',{'Cluster','NTraces'});
if ~isempty(traceSummary)
    varNames = string(traceSummary.Properties.VariableNames);
    skip = ["TraceID","OriginalTraceID","SourceTraceID", ...
        "ConditionID","TraceIndex","OriginalRow","TraceNumber","Cluster"];
    for j = 1:numel(varNames)
        nm = varNames(j);
        v = traceSummary.(char(nm));
        if (~isnumeric(v) && ~islogical(v)) || size(v,2)~=1 || any(strcmpi(nm,skip))
            continue;
        end
        a = NaN(K,1);
        for k = 1:K
            a(k) = mean(double(v(idx==k)),'omitnan');
        end
        means.(char(nm)) = a;
    end
end

%% Plot

if params.Clusters == 1
    t = (1:nTime)';
    if isfield(params,'Time') && nTime>1
        t = linspace(0,params.Time,nTime)';
    end
    fig = figure('Name',char(string(conditionName)+" Trace Clusters"));
    plot(t,traceMeans,'LineWidth',2);
    xlabel('Elapsed time (h)'); ylabel('Mean signal (AU)');
    %Label Clusters with num.
    legend(arrayfun(@(k) sprintf('Cluster %d (n=%d)',k, extra.ClusterCounts(k)), 1:K, 'UniformOutput', false), 'Location','best');
    title(string(conditionName),'Interpreter','none');
    Utils.PlotLogic(params,string(conditionName)+"_TraceClusters",fig);

    if numel(groups)>1
        fig = figure('Name',char(string(conditionName)+" Trace Composition"));
        bar(perc,'stacked');
        xlabel('Condition ID'); ylabel('Fraction of valid traces (%)');
        set(gca,'XTick',1:numel(groups),'XTickLabel',string(groups));
        legend(arrayfun(@(k) sprintf('Cluster %d (n=%d)',k, extra.ClusterCounts(k)), 1:K, 'UniformOutput', false), 'Location','best');
        title('Cluster composition');
        Utils.PlotLogic(params,string(conditionName)+"_TraceComposition",fig);
    end
end

% Four-panel K evaluation: Calinski-Harabasz, Davies-Bouldin,
% Gap, and Silhouette. The selected params.Score still determines K.
if params.Eval == 1
    fig = figure('Name',char(string(conditionName)+" Trace K Evaluation"));
    panel = tiledlayout(2,2,'TileSpacing','compact','Padding','compact');
    title(panel,string(conditionName)+" - Trace clustering K evaluation", ...
        'Interpreter','none');
    colors = lines(numel(criteriaNames));

    for c = 1:numel(criteriaNames)
        nexttile;
        metric = criteriaNames(c);
        if isfield(evaluations,char(metric)) && ~isempty(evaluations.(char(metric)))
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
        Utils.PlotLogic(params,string(conditionName)+"_TraceKEvaluation",fig);
end
end
