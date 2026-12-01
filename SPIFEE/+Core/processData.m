% processData
% ------------------------------------------------------------
% Performs preprocessing and quality control on raw fluorescence data.
% 
% File loading and structure parsing
% Orientation correction
% Missing data filtering and optional interpolation
% Jaggedness metrics computation
% Normalization (Basal or Max)
%
% Input:
%   Files, location - file references
%   params - processing parameters
%
% Output:
%   dataStruct contains:
%   .data - filtered and processed traces
%   .IDs - indices of retained traces
%   .names - condition name
%   .Fullname - prefixed condition name
%   .JaggedCol - column jaggedness metric
%   .JaggedRow - row jaggedness metric

function dataStruct = processData(Files, location, params)
%Preprocessing with explicit trace-level missingness QC.
% Rows = time points; columns = original cell/trace IDs.

% Threshold Scope problem:
% Fill == 0 retains only fully observed traces; Fill == 1 interpolates over TIME.
% DataProcessing_Info retains legacy labels; TraceQC is one row per source trace.

%What kind of input is Files?
if ischar(Files) || isstring(Files), Files = cellstr(Files); 
end

%Not sure if this does anything ever. Should be taken care of at this stage
validateattributes(params.Thresh, {'numeric'}, {'scalar','finite','>=',0,'<=',100});

%numFiles
numFiles = numel(Files);
assert(numFiles>0,'SPIFEE:NoFiles','No input files.');

%Create blank and create struct
emptyEntry = struct('name', [],'Fullname',[],'data',[], 'IDs',[], ...
    'JaggedCol',[],'JaggedRow',[],'DataProcessing_Info',[], ...
    'TraceQC',[],'MissingCounts',[],'RawSize',[]);
dataStruct = repmat(emptyEntry,1,numFiles);

%Go through files.
for i = 1:numFiles
    fileName = string(Files{i});
    [~,stem,ext] = fileparts(fileName);
    conditionName = string(stem);
    if isempty(location), filePath = char(fileName);
    else, filePath = fullfile(char(location),char(fileName)); end
    switch lower(ext)
        %IF CSV, readmatrix()
        case '.csv'
            Data = readmatrix(filePath);
        %IF .mat load filepath, plus args.
        case '.mat'
            fileContent = load(filePath);
            field = '';
            if isfield(params,'Field'), field = char(string(params.Field)); end
            Data = localMatrix(fileContent,field,0);
        %Catch error
        otherwise
            error('SPIFEE:UnsupportedFormat','Unsupported format %s (MAT/CSV only): %s',ext,fileName);
    end

    %User data orientation. Needs to be in columns for the rest of it
    if params.Vert == 0, Data = Data.'; 
    end

    Data = double(Data);

    %Check for inf values
    if any(isinf(Data(:)))
        error('SPIFEE:InfiniteData','Input %s contains Inf. Convert explicit missing-value sentinels to NaN.',fileName);
    end

    % Get size and traces.
    [nTime,nOriginal] = size(Data);

    %Missing handle / numbers / IDS
    missingMask = isnan(Data);
    missingByTrace = sum(missingMask,1);
    missingByTime = sum(missingMask,2);
    missingPct = 100*missingByTrace/nTime;
    allMissing = missingByTrace == nTime;
    overThreshold = (missingPct > params.Thresh) & ~allMissing;
    eligible = (missingPct <= params.Thresh) & ~allMissing;
    
    %Threshold scope mask stuff
    if logical(params.Fill)
        retainedMask = eligible;
    else
        retainedMask = (missingByTrace == 0);
    end

    %Caclulate masks for what makes the cut and what doesn't
    excludedNoFill = ~logical(params.Fill) & eligible & (missingByTrace > 0);
    excludedAllMissing = allMissing;
    retainedIDs = find(retainedMask);
    
    %No traces remaining catch
    if isempty(retainedIDs)
        error("No Traces retained, data is potentially in the wrong oritentation, isn't loading properly, or doesn't contatin sufficent" + ...
            "amounts of non NaN values")
    end

    %more mask caclulations
    imputedMask = retainedMask & (missingByTrace > 0);
    unchangedMask = retainedMask & (missingByTrace == 0);
    excludedMask = ~retainedMask;
    processed = Data(:,retainedIDs);
    % IF there is data, fill missing
    if any(imputedMask)
        % Dimension 1 = TIME, independently interpolate each retained cell.
        processed = fillmissing(processed,'linear',1,'EndValues','nearest'); %linera interp 1 vs 2, 1 is by cells, 2 is by neighbors 
    end
    assert(~any(~isfinite(processed(:))), 'SPIFEE:InterpolationFailed', ...
        'Nonfinite values remain after interpolation for %s.',fileName);

    % Per-trace audit, original trace IDs are never renumbered.
    status = repmat("ExcludedThreshold",nOriginal,1);
    status(overThreshold) = "ExcludedThreshold";
    status(excludedAllMissing) = "ExcludedAllMissing";
    status(excludedNoFill) = "ExcludedNoFill";
    status(imputedMask) = "Imputed";
    status(unchangedMask) = "Unchanged";
    valuesFilled = zeros(nOriginal,1);
    valuesFilled(imputedMask) = missingByTrace(imputedMask).';
    traceQC = table((1:nOriginal)',missingByTrace',missingPct', ...
        retainedMask',valuesFilled,status, ...
        'VariableNames',{'OriginalTraceID','MissingCount','MissingPct', ...
        'Retained','ValuesImputed','Status'});

    % Backward-compatible row names with membership/counts.
    rowNames = {'Traces with imputed data IDX';'NumNA1'; ...
        'Traces without NA IDX';'NumNA2'; ...
        'Traces filtered out (Threshold)';'NumNA3'; ...
        'TotalTracesUsed';'TotalTracesFilteredOut'; ...
        'numNaN_PerRow';'numNaN_PerCol'; ...
        'ExcludedNoFillIDs';'ExcludedAllMissingIDs'; ...
        'TotalMissingValuesImputed';'OriginalTraceIDsKept'; ...
        'ThresholdPct';'FillEnabled'};
    
    QCvalues = {find(imputedMask);missingByTrace(imputedMask); ...
        find(unchangedMask);missingByTrace(unchangedMask); ...
        find(overThreshold);missingByTrace(overThreshold); ...
        numel(retainedIDs);nnz(excludedMask); ...
        missingByTime;missingByTrace;find(excludedNoFill); ...
        find(excludedAllMissing);sum(valuesFilled);retainedIDs; ...
        params.Thresh;logical(params.Fill)};
    M = table(QCvalues,'RowNames',rowNames,'VariableNames',{'Value'});
    assert(size(processed,2) == numel(retainedIDs), 'SPIFEE:IDMismatch', ...
        'Processed columns do not match the stored original IDs.');

    % Run continuity/QC before normalization; suppress figures unless asked.
    [cCol,cRow] = Utils.computeJagged(params,processed);
    normName = string(params.Norm);
    switch lower(normName)
        case {'','none'}
        case 'basal'
            denominator = processed(1,:);
            processed = safeNormalize(processed,denominator,conditionName);
        case 'max'
            denominator = max(processed,[],1);
            processed = safeNormalize(processed,denominator,conditionName);
        otherwise
            error('SPIFEE:UnknownNorm','Unknown normalization: %s',normName);
    end
    if isfield(params,'QCFigures') && params.QCFigures
        Utils.MissingEval(conditionName,params,Data);
    end
    %Store Data
    dataStruct(i).name = conditionName;
    dataStruct(i).Fullname = "Condition_" + conditionName;
    dataStruct(i).data = processed;
    dataStruct(i).IDs = retainedIDs;
    dataStruct(i).JaggedCol = cCol;
    dataStruct(i).JaggedRow = cRow;
    dataStruct(i).DataProcessing_Info = M;
    dataStruct(i).TraceQC = traceQC;
    dataStruct(i).MissingCounts = missingByTime;
    dataStruct(i).RawSize = [nTime,nOriginal];
end
end

function y = safeNormalize(x,denominator,conditionName)
% Fail visibly rather than silently emitting infinite/NaN data.
if any(~isfinite(denominator) | abs(denominator)<1e-12)
    error('SPIFEE:InvalidNormalization', ...
        'Zero/nonfinite normalization denominator in %s.',conditionName);
end
y = x./denominator;
end

function Data = localMatrix(x,field,depth)
% Recursively unwrap ordinary MAT structures and cell-of-traces.
if depth>6, error('SPIFEE:StructureDepth','MAT nesting too deep.'); end
    if isnumeric(x)
        Data = x;
    elseif iscell(x)
        assert(isvector(x),'SPIFEE:CellFormat','Expected a vector of numeric traces.');
        n = numel(x);
        lengths = cellfun(@numel,x);
        Data = NaN(max(lengths),n);
        for q=1:n
            if isempty(x{q}),continue,end
            assert(isnumeric(x{q}) && isvector(x{q}), ...
                'SPIFEE:CellFormat','Every cell must contain a numeric vector.');
            y=x{q}(:);
            Data(1:numel(y),q)=y;
        end
    elseif isstruct(x)
        assert(isscalar(x),'SPIFEE:StructFormat','Expected scalar struct wrapper.');
        fns=fieldnames(x);
        if ~isempty(field) && isfield(x,field)
            Data = localMatrix(x.(field),'',depth+1);
        elseif numel(fns)==1
            Data = localMatrix(x.(fns{1}),field,depth+1);
        else
            error('SPIFEE:AmbiguousStructure', ...
                'Multiple fields: specify params.Field (e.g. %s).',strjoin(fns,', '));
        end
    else
        error('SPIFEE:UnsupportedData','Input must be numeric, cell array or struct.');
    end
end
