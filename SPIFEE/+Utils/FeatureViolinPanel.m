function [fig, summary] = FeatureViolinPanel(fs, conditionNames, featureNames)
% Violin Panel
%---------------------------------------------------------------------------
% Creates a violin plot of each peak for each feature with each condition
% [fig, summary] = Utils.FeatureViolinPanel(fs, conditionNames)
% [fig, summary] = Utils.FeatureViolinPanel(fs, conditionNames, featureNames)
%
% INPUT
%   fs =  SPIFEE featureStruct. Each fs(i) contains
%   FeatsRaw and a Features table with feature names in RowNames.
%   
%   conditionNames Names/order for the figure, e.g. results.AnalysisOrder.
%   featureNames   Optional explicit feature-row labels, if the Features
%                  table does not have RowNames. %TODO remove, should be
%                  redundant.
%
% OUTPUT
%   fig. Figure handle. Caller handles saving/exporting.
%   summary. Table of all-peak distributions (N, mean, median, Q1, Q3).

if nargin < 3, featureNames = []; end
if nargin < 2, conditionNames = []; end

nConditions = numel(fs);
if isempty(conditionNames)
    if isfield(fs,'name')
        conditionNames = string({fs.name});
    else
        conditionNames = "Condition " + string(1:nConditions);
    end
end
conditionNames = string(conditionNames(:));

features = ["Height","Location","Width","Prominence", "Frequency","Integral"];
units = ["Peak height (a.u.)", "Peak time (h)", ...
         "Peak width (h)", "Peak prominence (a.u.)", ...
         "Frequency (h^{-1})", ...
         "Peak integral (a.u. h)"];

% Extract feature matrices and row names from each condition.
data = cell(nConditions,1);
names = cell(nConditions,1);

%Go through each condition
for c = 1:nConditions
    if isfield(fs,'FeatsRaw') && isnumeric(fs(c).FeatsRaw)
        X = double(fs(c).FeatsRaw);
    elseif isfield(fs,'Features') && istable(fs(c).Features)
        X = double(table2array(fs(c).Features));
    else
        error('FeatureViolinPanel: condition %d has no FeatsRaw matrix or Features table.',c);
    end
    assert(ismatrix(X), 'FeatureViolinPanel: expected features x peaks matrix.');

    if ~isempty(featureNames)
        rowNames = string(featureNames(:));
    elseif isfield(fs,'Features') && istable(fs(c).Features) && ...
            ~isempty(fs(c).Features.Properties.RowNames)
        rowNames = string(fs(c).Features.Properties.RowNames(:));
    elseif isfield(fs,'FeatureNames') && ~isempty(fs(c).FeatureNames)
        rowNames = string(fs(c).FeatureNames(:));
    else
        error(['FeatureViolinPanel: feature row names unavailable for condition %d. ' ...
               'Pass FeatureNames as the third argument.'],c);
    end
    assert(numel(rowNames)==size(X,1), ...
        'FeatureViolinPanel: row labels and FeatsRaw rows differ in condition %d.',c);

    data{c} = X;
    names{c} = rowNames;
end

% Retain supported features that are present in ALL conditions.
keep = false(size(features));
rowByCondition = zeros(nConditions,numel(features));
for f = 1:numel(features)
    aliases = featureAliases(features(f));
    for c = 1:nConditions
        rowByCondition(c,f) = rowIndex(names{c},aliases);
    end
    present = rowByCondition(:,f)>0;
    if any(present) && ~all(present)
        error('FeatureViolinPanel: feature %s is missing in some conditions.',features(f));
    end
    keep(f) = all(present);
end
if ~any(keep)
    error('FeatureViolinPanel: no supported signal features found in SPIFEE data.');
end
if any(~keep)
    fprintf('FeatureViolinPanel: skipping absent feature(s): %s\n', ...
        char(strjoin(features(~keep),', ')));
end
features = features(keep);
units = units(keep);
rowByCondition = rowByCondition(:,keep);
nFeatures = numel(features);

% Retain peak values for each feature and experimental condition.
measurements = cell(nFeatures,nConditions);
nRows = nFeatures*nConditions;
summaryFeature = strings(nRows,1);
summaryCondition = strings(nRows,1);
summaryN = zeros(nRows,1);
summaryMean = nan(nRows,1);
summaryMedian = nan(nRows,1);
summaryQ1 = nan(nRows,1);
summaryQ3 = nan(nRows,1);

for f = 1:nFeatures
    for c = 1:nConditions
        X = data{c};
        vals = X(rowByCondition(c,f),:).';
        v = vals(isfinite(vals));
        measurements{f,c} = v;
        r = (f-1)*nConditions+c;
        summaryFeature(r) = features(f);
        summaryCondition(r) = conditionNames(c);
        summaryN(r) = numel(v);
        if ~isempty(v)
            summaryMean(r) = mean(v);
            summaryMedian(r) = median(v);
            summaryQ1(r) = simplePercentile(v,25);
            summaryQ3(r) = simplePercentile(v,75);
        end
    end
end
summary = table(summaryFeature,summaryCondition,summaryN, summaryMean,summaryMedian,summaryQ1,summaryQ3, ...
    'VariableNames',{'Feature','Condition','NumPeaks', 'Mean','Median','Q1','Q3'});

% Draw grouped violins on one tiled figure.
nCols = min(3,nFeatures);
nPlotRows = ceil(nFeatures/nCols);
fig = figure('Color','w','Renderer','painters', ... %apparently renderer will be removed.... TODO
    'Name','SPIFEE - Feature Violin Panel','NumberTitle','off', ...
    'Units','inches','Position',[1 1 6*nCols 3.5*nPlotRows]);
tl = tiledlayout(fig,nPlotRows,nCols, 'TileSpacing','compact','Padding','compact');

colors = lines(nConditions);

for f = 1:nFeatures
    ax = nexttile(tl,f);
    hold(ax,'on');

    for c = 1:nConditions
        drawViolin(ax,measurements{f,c},c,colors(c,:));
    end

    %TO DO add mean line? Quartile lines?
    title(ax,features(f),'FontWeight','bold','Interpreter','none');
    ylabel(ax,units(f),'Interpreter','tex');
    xlim(ax,[0.5,nConditions+0.5]);
    ax.XTick = 1:nConditions;
    ax.XTickLabel = cellstr(conditionNames);
    ax.TickLabelInterpreter = 'none';
    xtickangle(ax,30);
    ax.FontSize = 10;
    ax.TickLength = [0 0];
    ax.YGrid = 'on';
    ax.GridAlpha = 0.2;
    ax.Box = 'off';
    ax.Layer = 'bottom';
    hold(ax,'off');
end
sgtitle(tl,'SPIFEE feature distributions', ...
    'FontWeight','bold');
end

%Local plotting helpers\-
function aliases = featureAliases(feature)
switch lower(char(feature))
    case 'height'
        aliases = ["Height","PeakHeight","Amplitude"];
    case 'location'
        aliases = ["Location","PeakLocation","PeakTime"];
    case 'width'
        aliases = ["Width","PeakWidth"];
    case 'prominence'
        aliases = ["Prominence","PeakProminence"];
    case 'frequency'
        aliases = ["Frequency","PeakFrequency"];
    case 'integral'
        aliases = ["Integral","PeakIntegral","AUC","AreaUnderCurve"];
    otherwise
        aliases = string(feature);
end
end

%Find Indexes
function idx = rowIndex(rowNames,aliases)
% Exact label match first; then allow unit suffixes like "Width (h)".
rows = normalizeNames(rowNames);
keys = normalizeNames(aliases);
idx = 0;
for k = 1:numel(keys)
    hit = find(rows==keys(k),1,'first');
    if ~isempty(hit),idx=hit;return;end
end
for k = 1:numel(keys)
    hit = find(startsWith(rows,keys(k)),1,'first');
    if ~isempty(hit),idx=hit;return;end
end
end

%Probably could just do in main
function s = normalizeNames(s)
s = lower(regexprep(string(s),'[^A-Za-z0-9]',''));
end

function drawViolin(ax,values,x,c)
v = values(isfinite(values));
v = v(:);
if isempty(v), return; end

q25 = simplePercentile(v,25);
q50 = simplePercentile(v,50);
q75 = simplePercentile(v,75);

% A density shape cannot be meaningfully estimated from <3 values, or
% when all values are identical. Eclectic edge case, but leave for now.
if numel(v)<3 || all(v==v(1))
    plot(ax,x+linspace(-.09,.09,numel(v)).',v,'o', ...
        'Color',c,'MarkerFaceColor',c,'MarkerSize',4, ...
        'HandleVisibility','off');
else
    sd = std(v);
    robustSD = (q75-q25)/1.34;
    scale = min(sd,robustSD);
    if ~(scale>0),scale=sd;end
    if ~(scale>0),scale=max(1,abs(q50))*.02;end
    bw = max(.9*scale*numel(v)^(-1/5),1e-12);
    y = linspace(min(v)-2*bw,max(v)+2*bw,160).';
    if min(v)>=0, y=y(y>=0);end
    if numel(y)<2, y=[min(v);max(v)];end
    z = (y-v.')/bw;
    density = mean(exp(-.5*z.^2),2)/(bw*sqrt(2*pi));
    if max(density)>0
        halfWidth = .32*density/max(density);
    else
        halfWidth = zeros(size(density));
    end
    patch(ax,[x-halfWidth;flipud(x+halfWidth)], ...
        [y;flipud(y)],c,'FaceAlpha',.70, ...
        'EdgeColor',c*.75,'LineWidth',.65, ...
        'HandleVisibility','off');
end

% Dark IQR segment and white median point, matching manuscript violins.
line(ax,[x x],[q25 q75],'Color',[.19 .22 .26],'LineWidth',2.2,'HandleVisibility','off');

plot(ax,x,q50,'o','MarkerSize',4.8, ...
    'MarkerEdgeColor',[.19 .22 .26], ...
    'MarkerFaceColor','white','LineWidth',.95, ...
    'HandleVisibility','off');
end

function value = simplePercentile(v,p)
% Linear interpolated percentile;
v = sort(v(isfinite(v)));
assert(~isempty(v),'simplePercentile: no finite values.');
if numel(v)==1,value=v(1);return;end
rank = 1+(numel(v)-1)*p/100;
lo = floor(rank);
hi = ceil(rank);
value = v(lo)+(rank-lo)*(v(hi)-v(lo));
end
