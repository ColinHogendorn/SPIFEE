function [Details,FiltData,Features,ThresholdsByTrace,PeakSampleIndices] = Feat(Data,Hours,lenPulse,idx,params)
%Peak data processing and feature extraction
%Written by Colin Hogendorn 6/7/22
%This function uses findpeaks() from the
%Signal Processing Toolbox for peaks and feature extraction

%Designed originally for processing p53 oscillations, but handles
%biological peak finding tasks

%This function uses a gaussian filter with an adaptive 
% time windows based upon the length of experiment for smoothing the
%data, uses findpeaks() on the smoothed data, and then calculates and
%outputs features in a 2d array

%Data => a 2d array of fluorescent intensities with cell 1 being the first
%column and so on. 
%Hours => Elapsed time from the first to last frame (hours)
%Temporal => Report timing features in hours; keep frame IDs separately.

[Points,NumCells] = size(Data);

%Various checks to make sure the data isn't weird
assert(Points>=3 && isfinite(Hours) && Hours>0, 'SPIFEE:InvalidTime','Requires >=3 samples and positive first-to-last duration in hours.');
assert(isfinite(lenPulse) && lenPulse>0,'SPIFEE:InvalidPeriod','Expected pulse period must be positive (hours).');
assert(numel(idx) == NumCells,'SPIFEE:IDMismatch','IDs must match columns.');
assert(all(isfinite(Data(:))), 'SPIFEE:UnprocessedNaN','Feature extraction requires finite data. Run Core.processData first.'); %prommatic error. if they run this step without handling NaNs

%Hours per point. and vice versa
dt = Hours/(Points-1);
PointPerHour = 1/dt;
timeVector = (0:Points-1)'*dt;

%Grab filt name from params. See Supplement for Filtering method details
filterName = string(params.Filt);
switch filterName
    case {'Default','Default Gaussian',''}
        method="gaussian"; factor = 1/3;
    case 'Gaussian (Strict)'
        method="gaussian"; factor = 1;
    case 'Gaussian (Loose)'
        method="gaussian"; factor = 1/6;
    case {'Savitsky-Golay','Savitzky-Golay'}
        method="sgolay"; factor = 1/3;
    case {'Savitsky-Golay (Strict)','Savitzky-Golay (Strict)'}
        method="sgolay"; factor = 1;
    case {'Savitsky-Golay (Loose)','Savitzky-Golay (Loose)'}
        method="sgolay"; factor = 1/6;
    case {'None','No Filter'}
        method="none"; factor = 0;
    otherwise
        error('SPIFEE:UnknownFilter','Unknown filter: %s',filterName);
end

windowPoints=0;
%IF no smoothing
if method == "none"
    FiltData = Data;
else
    windowPoints = max(3,round(lenPulse*PointPerHour*factor));
    windowPoints = min(windowPoints,Points);
    if method == "sgolay" && mod(windowPoints,2) == 0
        windowPoints = windowPoints-1;
    end
    if windowPoints < 3
        FiltData = Data;
    else
        FiltData = smoothdata(Data,1,method,windowPoints);
    end
end

%AvgMax and AvgMin give general treatment wide general top and bottomof the
%values.
AvgMax=mean(max(FiltData,[],1));
AvgMin=mean(min(FiltData,[],1));

% ThresholdScope is intentionally optional Current default is "Condition"
% wide with how we have normally been using it.
thresholdScope="Condition";
if isfield(params,'ThresholdScope')
    thresholdScope=string(params.ThresholdScope);
end
if ~ismember(lower(thresholdScope),["condition","trace"])
    error('SPIFEE:ThresholdScope', ...
        'ThresholdScope must be Condition or Trace.');
end

strength=string(params.PeakParams);

%TODO pop up option in the GUI for manually
%Data smoothing options
switch strength
    case 'Strict'
        heightDiv = 5; promDiv = 10; spacingDiv = 5; widthMultiplier = 5;
    case 'Loose'
        heightDiv = 15; promDiv = 20; spacingDiv = 15; widthMultiplier = 15;
    case {'Default',''}
        heightDiv = 10; promDiv = 15; spacingDiv = 10; widthMultiplier = 10;
    otherwise
        error('SPIFEE:PeakParams','Unknown peak strength: %s',strength);
end

%TODO pop up option in the GUI for manually
%entering arameters for findpeaks based on hour?
minDistance = PointPerHour * lenPulse / spacingDiv;
minWidth = PointPerHour * lenPulse / spacingDiv;
maxWidth = PointPerHour * lenPulse * widthMultiplier;

% Smoothing occurs independently by time within each trace. Only the
% amplitude thresholds differ by ThresholdScope.
%Threshold scope follow up. Independent of trace or not.
if lower(thresholdScope)=="trace"
    referenceMax = max(FiltData,[],1)';
else
    referenceMax = repmat(AvgMax,NumCells,1);
end

%Trace wide thresholds.
heightByTrace = referenceMax/heightDiv;
promByTrace = max(0,referenceMax/promDiv);
ThresholdsByTrace = table(idx(:),repmat(thresholdScope,NumCells,1), ...
    referenceMax,heightByTrace,promByTrace, ...
    'VariableNames',{'OriginalTraceID','ThresholdScope', ...
    'ReferenceMax','MinPeakHeight','MinPeakProminence'});

% Summaries only. Individual effective thresholds are in ThresholdsByTrace.
if lower(thresholdScope) == "condition"
    minHeight = AvgMax/heightDiv;
    minProm = max(0,AvgMax/promDiv);
else
    minHeight = mean(heightByTrace);
    minProm = mean(promByTrace);
end

%eps = floating point accuracy. In case minDist is 0.
minDistance=max(eps,minDistance);
minWidth=max(eps,minWidth);
peakMethod="findpeaks"; %Default detector for v1

%Check if PeakMethod has a field, double check string.
if isfield(params,'PeakMethod'),peakMethod=string(params.PeakMethod);
end

%check if its one of the 2 options. Implement option in GUI
if ~ismember(lower(peakMethod),["localmax","findpeaks"])
    error('SPIFEE:PeakMethod','Unknown peak detector: %s',peakMethod);
end

%Param Labels
paramLabels = ["Average Max Value of Traces";...
    "Avg Minimum Value of Traces"; ...
    "Mean Minimum Peak Height (see per-trace table)";...
    "Mean Minimum Peak Prominence (see per-trace table)"; ...
    "Minimum Distance between Peaks (Hours)"; ...
    "Minimum Width of a Peak (Hours)";...
    "Maximum Width of a Peak (Hours)"; ...
    "Points Per Hour";"Elapsed Hours";...
    "Smoothing Window (samples)";...
    "Sample Interval (hours)";"Smoothing Window (hours)"];

paramValues=[AvgMax;AvgMin;minHeight;minProm;minDistance/PointPerHour; ...
    minWidth/PointPerHour;maxWidth/PointPerHour;PointPerHour;Hours;windowPoints;...
    dt;windowPoints*dt];
Details=table(paramLabels,paramValues,'VariableNames',{'Parameter','Value'});

%Build output feat table
Features=zeros(12,0);  % Always return 12 x N, including no-peaks data.
PeakSampleIndices=zeros(1,0); % Keep the original frame for each peak.

%For each Cell
for i=1:NumCells
    %Get Trace
    signal=FiltData(:,i);

    %Define lower bounts
    localMinHeight=heightByTrace(i);
    localMinProm=promByTrace(i);

    %use Different algs
    switch lower(peakMethod)
        case 'findpeaks'
            %First 4 Features
            [pks,locs,w,p]=findpeaks(signal, ...
                'MinPeakHeight',localMinHeight,'MinPeakProminence',localMinProm, ...
                'MinPeakDistance',minDistance,'MinPeakWidth',minWidth, ...
                'MaxPeakWidth',maxWidth,'WidthReference','halfprom');

            %new: Localmax
        case 'localmax'
            % Candidate positions from islocalmax; use findpeaks for
            % reproducible half-prominence widths and reported prominence.
            mask=islocalmax(signal, ...
                'MinProminence',localMinProm, 'MinSeparation',minDistance, ...
                'FlatSelection','first');
            candidateLocs=find(mask & signal>=localMinHeight);
            
            %use findpeaks for other features to stay consistent in
            %downstream feature table construction
            [allPks,allLocs,allW,allP]=findpeaks(signal,'WidthReference','halfprom');
            [isMatched,at]=ismember(candidateLocs,allLocs);
            at=at(isMatched);
            passes=(allW(at)>=minWidth) & (allW(at)<=maxWidth) & (allP(at)>=localMinProm);
            at=at(passes);
            locs=allLocs(at);
            pks=allPks(at);
            w=allW(at);
            p=allP(at);
    end

    % Force column vectors for consistent concatenation below.
    pks=pks(:);locs=locs(:);w=w(:);p=p(:);
    n=numel(pks);

    %Caculate Interpeak Frequency
    if n==0,continue,end
    if n>=2
        frequency=(n-1)/((locs(end)-locs(1))*dt);
    else
        frequency=NaN; % Interpeak frequency undefined for <2 events.
    end

    %Caclulate AUC
    auc=NaN(n,1);
    for z=1:n
        tCenter=timeVector(locs(z));
        halfWidthHours=(w(z)*dt)/2;
        a=max(timeVector(1),tCenter-halfWidthHours);
        b=min(timeVector(end),tCenter+halfWidthHours);
        tInternal=timeVector(timeVector>a & timeVector<b);
        tSeg=[a;tInternal;b];
        ySeg=interp1(timeVector,signal,tSeg,'linear');
        auc(z)=trapz(tSeg,ySeg);
    end

    %Peak Over Basal value
    peakOverBasal=NaN(n,1);
    if abs(AvgMin)>1e-12
        peakOverBasal=pks./AvgMin;
    end

    %Store block.
    %Location is now in hours. Sample indices are stored separately.
    block=[pks.';timeVector(locs).';(w.'*dt);p.'; ...
        repmat(frequency,1,n);auc.';1:n;repmat(idx(i),1,n); ...
        repmat(AvgMax,1,n);repmat(AvgMin,1,n); ...
        peakOverBasal.';repmat(n,1,n)];
    %This funky tidbit keeps the code analyzer not mad. Unavoidable to have
    %non preallocated size arrays since we dont know numpeaks aprior
    Features=[Features,block]; %#ok<AGROW>
    PeakSampleIndices=[PeakSampleIndices,locs.']; %#ok<AGROW>
end
end
