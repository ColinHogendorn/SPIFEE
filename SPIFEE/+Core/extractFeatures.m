% extractFeatures
% ------------------------------------------------------------
% Handles feature extraction for each condition. Kind of a master script
% for it. 
%
% Input:
%   params - processing parameters
%   dataStruct - Current Struct with the raw data
%
% Output:
%   params - updated params struct with output folder
%   dataStruct - Output struct with the extracted features, smoothed data,
%   and all data processing info. 

function featureStruct = extractFeatures(dataStruct,params)
%New way of constructing the output feature tables.

%Feat names
featureNames=["Height","LocationHours","Width","Prominence","Frequency", ...
    "Integral","Peak#","Trace#","AvgMax","AvgMin", ...
    "Peak over Basal","NumPeaks"];

%More bookeeping broader stuff
entry=struct('name',[],'Fullname',[],'Features',[],'FeatsRaw',[], ...
    'Smoothed',[],'Filtered',[],'Details',[],'IDs',[],'Means',[], ...
    'AvgTrace',[],'DataProcessing_Info',[],'TraceQC',[], ...
    'ThresholdsByTrace',[],'PeakSampleIndices',[],'PeakEvents',[],'TraceSummary',[], ...
    'TracesWithPeaks',[],'TracesWithoutPeaks',[]);

%Create full table
featureStruct=repmat(entry,1,numel(dataStruct));
for i=1:numel(dataStruct)
    curr=dataStruct(i);
    [details,smoothed,features,thresholdsByTrace,peakIndices]=Utils.Feat(curr.data,params.Time, ...
        params.Freq,curr.IDs,params);
    
    %Trace and Peak strings
    varNames=cellstr("Trace"+string(features(8,:))+"Peak"+string(features(7,:)));
    featTable=array2table(features,'RowNames',cellstr(featureNames),'VariableNames',varNames);
    featureStruct(i).name=curr.name;
    featureStruct(i).Fullname=curr.Fullname;
    featureStruct(i).Features=featTable;
    featureStruct(i).FeatsRaw=features;
    featureStruct(i).Smoothed=smoothed;
    featureStruct(i).Filtered=curr.data;
    featureStruct(i).Details=details;
    featureStruct(i).IDs=curr.IDs;
    featureStruct(i).DataProcessing_Info=curr.DataProcessing_Info;
    featureStruct(i).TraceQC=curr.TraceQC;
    featureStruct(i).ThresholdsByTrace=thresholdsByTrace;
    featureStruct(i).PeakSampleIndices=peakIndices;
    [featureStruct(i).PeakEvents,featureStruct(i).TraceSummary, ...
        featureStruct(i).TracesWithPeaks, ...
        featureStruct(i).TracesWithoutPeaks] = ...
        Core.buildTraceTables(featureStruct(i), params.Time);
    %Optiona vals
    if isfield(params,'Avg') && params.Avg
        featureStruct(i).AvgTrace=mean(smoothed,2);
    end
    if (isfield(params,'Means') && params.Means) || ...
            (isfield(params,'Avg') && params.Avg)
        if isempty(features)
            featureStruct(i).Means=NaN(12,1);
        else
            featureStruct(i).Means=mean(features,2,'omitnan');
        end
    end
end
end
