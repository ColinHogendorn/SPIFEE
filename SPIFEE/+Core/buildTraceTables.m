function [events, traces, withPeaks, withoutPeaks] = buildTraceTables(fs, elapsedHours)
%Build spiffe outputs regardless of found peaks or not.
% elapsedHours = duration from first to last sample; uniform sampling.
% There are four outputs:
%   events        : one row per detected peak (can be empty)
%   traces        : one row per RETAINED original trace (including zero peaks)
%   withPeaks     : subset with >=1 detected event
%   withoutPeaks  : subset with 0 detected events
% Note: excluded source traces remain visible only in fs.TraceQC;
% They are NOT treated as cells without detected peaks.
%
% InterpeakFrequencyPerHour = (N-1)/(lastPeakTime-firstPeakTime), N >= 2.
% EventRatePerHour = N/elapsedHours for all traces (including N = 0).
% Signal units follow the user's selected normalization.

validateattributes(elapsedHours, {'numeric'}, {'scalar','positive','finite'});
%All Raw Features and ids
raw = fs.FeatsRaw;
ids = fs.IDs(:);

%Traces that were pulled and filtered
processed = fs.Filtered;
smoothed = fs.Smoothed;
[nTime,nTraces] = size(smoothed);

%Assertions
assert(nTime >= 2 && nTraces == numel(ids), 'SPIFEE:TraceTableDimensions','Smoothed matrix and retained IDs mismatch.');
assert(isequal(size(processed),size(smoothed)), 'SPIFEE:TraceTableDimensions','Filtered and smoothed shapes differ.');
assert(size(raw,1)==12, 'SPIFEE:TraceTableSchema', 'Expected legacy 12-row feature matrix.');
peakSampleIndices = fs.PeakSampleIndices(:);
assert(numel(peakSampleIndices)==size(raw,2), 'SPIFEE:PeakIndexCount', ...
    'Peak sample indices must match the feature columns.');
assert(isempty(raw) || all(ismember(raw(8,:),ids)), 'SPIFEE:TraceTableIDs','Feature contains a non-retained trace ID.');

%Get time and coindtions / ids of when things happened
dt = elapsedHours/(nTime-1);
assert(all(peakSampleIndices>=1 & peakSampleIndices<=nTime & ...
    peakSampleIndices==round(peakSampleIndices)), ...
    'SPIFEE:PeakIndexRange', 'Peak frame IDs outside input time grid.');
assert(all(abs(raw(2,:)'-((peakSampleIndices-1)*dt)) < 1e-9*max(1,elapsedHours)), ...
    'SPIFEE:PeakTimeMismatch', 'Peak hours do not agree with frame IDs.');
nEvents = size(raw,2);
condition = repmat(string(fs.name),nEvents,1);
events = table(condition, raw(8,:)',raw(7,:)',peakSampleIndices, ...
    raw(2,:)',raw(1,:)',raw(3,:)',raw(4,:)',raw(6,:)', ...
    'VariableNames',{'Condition','OriginalTraceID','PeakNumber', ...
    'PeakSampleIndex','PeakTimeHours','PeakHeight','PeakWidthHours', ...
    'PeakProminence','PeakIntegralSignalHours'});

%Save Quality Control Polot
qc = fs.TraceQC;
[found,qci] = ismember(ids,qc.OriginalTraceID);
assert(all(found) && all(qc.Retained(qci)),'SPIFEE:TraceTableQC','Trace IDs do not reconcile with TraceQC.');

%Num Peaks, final condition wide values
nPeak = zeros(nTraces,1);
interpeakFrequency = NaN(nTraces,1);
interpeakInterval = NaN(nTraces,1);
meanHeight = NaN(nTraces,1);
meanWidth = NaN(nTraces,1);
meanProminence = NaN(nTraces,1);
meanIntegral = NaN(nTraces,1);
firstPeakTime = NaN(nTraces,1);
lastPeakTime = NaN(nTraces,1);

%Go through each trace
for k=1:nTraces
    cols = raw(8,:)==ids(k);
    nPeak(k) = nnz(cols);
    if nPeak(k)==0, continue; end
    %Peak locations are already in hours, no second conversion here.
    peakHours = sort(raw(2,cols));
    firstPeakTime(k) = peakHours(1);
    lastPeakTime(k) = peakHours(end);
    meanHeight(k) = mean(raw(1,cols),'omitnan');
    meanWidth(k) = mean(raw(3,cols),'omitnan');
    meanProminence(k) = mean(raw(4,cols),'omitnan');
    meanIntegral(k) = mean(raw(6,cols),'omitnan');
    if nPeak(k)>=2
        totalPeakSpan = lastPeakTime(k)-firstPeakTime(k);
        assert(totalPeakSpan>0, 'SPIFEE:CoincidentPeaks', ...
            'A trace has distinct events at identical sample locations.');
        interpeakInterval(k) = totalPeakSpan/(nPeak(k)-1);
        interpeakFrequency(k) = 1/interpeakInterval(k);
    end
end

% All traces have the same first-to-last duration. These descriptors are
% intentionally independent of the peak detector and are NOT "noise-only"
% estimates: real fast signaling fluctuations may contribute to them.
meanSignal = mean(smoothed,1)';
stdSignal = std(smoothed,0,1)';
rangeP10P90 = (prctile(smoothed,90,1)-prctile(smoothed,10,1))';
smoothingResidualSD = std(processed-smoothed,0,1)';
time = (0:nTime-1)'*dt;
tCentered = time-mean(time);
slopeSignalPerHour = (tCentered' * (smoothed - mean(smoothed,1)) / ...
    sum(tCentered.^2))';

%Peak Class, if its in no peaks, single peaks, mult peaks
peakClass = repmat("NoDetectedPeaks",nTraces,1);
peakClass(nPeak==1)="SingleDetectedPeak";
peakClass(nPeak>=2)="MultipleDetectedPeaks";

%Kinda complicated, but this just creates a table based on the number of
%those traces. This is the Broad overall table.
traces = table(repmat(string(fs.name),nTraces,1),ids, ...
    qc.Status(qci),qc.MissingPct(qci),qc.ValuesImputed(qci), ...
    nPeak,nPeak>0,peakClass,nPeak/elapsedHours, ...
    interpeakFrequency,interpeakInterval, ...
    firstPeakTime,lastPeakTime, ...
    meanHeight,meanWidth,meanProminence,meanIntegral, ...
    meanSignal,stdSignal,rangeP10P90,slopeSignalPerHour, ...
    smoothingResidualSD, ...
    'VariableNames',{'Condition','OriginalTraceID','QCStatus', ...
    'InputMissingPct','NumImputedSamples','NumPeaks','HasDetectedPeak', ...
    'PeakClass','EventRatePerHour','InterpeakFrequencyPerHour', ...
    'MeanInterpeakIntervalHours','FirstPeakTimeHours','LastPeakTimeHours', ...
    'MeanPeakHeight','MeanPeakWidthHours','MeanPeakProminence', ...
    'MeanPeakIntegralSignalHours','MeanSignal','SignalStd', ...
    'SignalP90MinusP10','SignalSlopePerHour','SmoothingResidualStd'});
withPeaks = traces(traces.HasDetectedPeak,:);
withoutPeaks = traces(~traces.HasDetectedPeak,:);

assert(height(withPeaks)+height(withoutPeaks)==nTraces,'SPIFEE:TraceTableCount','Trace table split does not reconcile.');
assert(sum(traces.NumPeaks)==nEvents,'SPIFEE:TraceTableCount','Trace peak counts do not equal event count.');
end
