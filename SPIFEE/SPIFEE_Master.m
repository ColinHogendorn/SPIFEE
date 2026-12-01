
%  SPIFEE_Master
% ------------------------------------------------------------
% Main orchestration function for the SPIFEE analysis pipeline.
%
% This function coordinates the full workflow:
%   1. Data loading (filePrompt or programmatic)
%   2. Preprocessing and filtering
%   3. Feature extraction
%   4. Downstream statistical and clustering analysis
%   5. Visualization and result export

function results = SPIFEE_Master(params, Files, location)
    
    % Pipeline
    %Programmatic runs can pass files and location. GUI still prompts.
    if nargin < 2, Files = []; end
    if nargin < 3, location = []; end
    [Files,location, params] = Core.loadData(params, Files, location);
    dataStruct      = Core.processData(Files, location, params);
    featureStruct   = Core.extractFeatures(dataStruct, params);
    results = Core.analyze(featureStruct,params);
end