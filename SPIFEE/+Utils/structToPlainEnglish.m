% Struct To English 
% --------------------------------------------------------------------------------------
% Write reproducibility settings derived from ACTUAL SPIFEE processing details.
% 
% INPUT:   
% params, Files, Details.Value (real upstream values), Data [time x cells].
% 
% OUTPUT:  
% Human-readable record txt and optional saved .txt file.


function txt = structToPlainEnglish(params,Files,Details,Data)
if iscell(Details), Details=Details{1}; 
end
[Points,NumCells]=size(Data);

windowPts=Details.Value(10);
dt=params.Time/(Points-1);

%Stil implementing LocalMax as an option..
peakMethod="LocalMax";
if isfield(params,'PeakMethod'), peakMethod=string(params.PeakMethod);
end
thresholdScope="Condition";

%This too.
if isfield(params,'ThresholdScope')
    thresholdScope=string(params.ThresholdScope);
end

normName=string(params.Norm);
if strlength(normName)==0,normName="None";
end

%Fill Description
fillFlag=logical(params.Fill);
if fillFlag
    interpDescription="Missing values in qualifying traces were interpolated " + ...
        "along time (dimension 1); leading/trailing gaps use nearest observations.";
else
    interpDescription="No interpolation; only fully observed traces were retained.";
end
%Build full lines
lines=[
    "SPIFEE v1.0 DEVELOPMENT / REPRODUCIBILITY RECORD";
    "Generated: " + string(datetime('now'));
    "MATLAB: " + string(version);
    "Inputs: " + strjoin(string(Files),", ");
    "Traces in representative matrix: " + string(NumCells);
    "Number of time points: " + string(Points);
    "Elapsed duration between first and last sample (h): " + string(params.Time);
    "Sample interval (h): " + string(dt);
    "Expected peak PERIOD (h), not measured frequency: " + string(params.Freq);
    "Filter requested: " + string(params.Filt);
    "Effective smoothing window (samples): " + string(windowPts);
    "Peak detector: " + peakMethod;
    "Peak threshold scope: " + thresholdScope;
    "Height/prominence thresholds in PeakParameters are MEANS if scope=Trace; " + ...
        "see per-condition ThresholdsByTrace for effective per-cell thresholds.";
    "Peak parameter strength: " + string(params.PeakParams);
    "Half-prominence width reference; width expressed in hours.";
    "Frequency (h^-1): (N-1)/(last peak time-first peak time), undefined for <2 peaks.";
    "Integral: raw signal area over symmetric width-centered time window; signal*hours.";
    "LocationHours: elapsed time from the first acquired frame (hours).";
    "PeakSampleIndices: original 1-based sample indices saved separately.";
    "Orientation (1=traces in columns): " + string(params.Vert);
    "Normalization: " + normName;
    "Fill enabled: " + string(fillFlag);
    "Missing-data allowance inclusive <= percent: " + string(params.Thresh);
    interpDescription;
    "Missing data all-trace exclusion: entirely missing traces are always excluded.";
    "Mean peak min height: " + string(Details.Value(3));
    "Mean peak min prominence: " + string(Details.Value(4));
    "Peak min separation (h): " + string(Details.Value(5));
    "Peak min width (h): " + string(Details.Value(6));
    "Peak max width (h): " + string(Details.Value(7));
    "Trace-level QC is in per-condition TraceQC and DataProcessing_Info tables.";
];
txt=strjoin(lines,newline);
if isfield(params,'Folder') && ~isempty(params.Folder)
    if ~exist(params.Folder,'dir'), mkdir(params.Folder); 
    end
    writelines(txt,fullfile(params.Folder,string(params.Name)+"_SPIFEE_Record_.txt"));
end
end
