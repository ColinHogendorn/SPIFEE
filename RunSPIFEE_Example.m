%% RunSPIFEE_Example - A simple two-condition SPIFEE run
% This example uses two p53 conditions included with the release.

%% 1. Choose your files
here = fileparts(mfilename('fullpath'));
location = fullfile(here, 'MarieDataDemo', 'ExampleData');
Files = {'P53_Nat.mat', 'P53_HighAmp.mat'};

% Add SPIFEE and all its subfolders to MATLAB's path
addpath(genpath(fullfile(here, 'SPIFEE')));


%% 2. Set the analysis options
params = struct();
% Data and peak detection
params.Field = '';               % Leave blank for a simple MAT file
params.Freq = 5.5;              % Expected pulse period, hours
params.Time = 24;               % Total recording duration, hours
params.Vert = 1;                % 1: time points in rows
params.Norm = "";                % No normalization
params.Fill = 1;                % Fill small missing-data gaps
params.Thresh = 10;             % Maximum percentage missing per trace
params.Filt = "Default";
params.PeakParams = "Default";
params.PeakMethod = "findpeaks";
params.ThresholdScope = "Condition";
params.QCFigures = 0;

% Choose what to plot/analyze
params.Avg = 1;                 % Plot average traces + SD for two files
params.Means = 1;               % Summarize feature means
params.Violins = 1;             % Plot ALL individual peak events
params.Heats = 0;
params.FirstPeak = 1;
params.Stats = 0;
params.Clusters = 1;
params.All = 1;
params.Eval = 0;

% Additional settings used by the pipeline
params.ClustConfigured = 0;
params.ClusterLevel = "Trace";
params.Score = 'CalinskiHarabasz';
params.ManClust = "5"; %manual K
params.ManClustAll = 5;
params.Cond = 0;
params.Output = [2 3];         % Save .fig and .png plots
params.Name = "SPIFEE_Example";
params.Folder = fullfile(here, 'Results', 'Example');

%% 3. Run SPIFEE
results = SPIFEE_Master(params, Files, location);

%% 4. Explore the output
% Example: detected peaks from the first condition
peaks = results.Condition_P53_Nat.PeakEvents;
disp(peaks(1:min(5,height(peaks)), :))
fprintf('Saved results to: %s\n', params.Folder);
