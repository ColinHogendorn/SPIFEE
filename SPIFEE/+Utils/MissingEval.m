% MissingEval Visualize trace missingness and a suggested time-point cutoff.
%---------------------------------------------------------------------------
% Visualize trace missingness and a suggested time-point cutoff.
%
% INPUT:   
% name, params with Thresh [%], data [time x raw cells]; NaN marks missing.
%
% OUTPUT:  
% Two figures, saved with Utils.PlotLogic; no numeric return.


function MissingEval(name, params,data)
    numTime = size(data,1);
    
    threshold = params.Thresh;
    
    %Missing per trace
    missing = isnan(data); 
    cum_missing = cumsum(missing, 1);
    n = (1:numTime)'; 
    percent_missing_prefix = cum_missing ./ n * 100;
    
    good_traces = (percent_missing_prefix <= threshold) & (cum_missing < n);   % logical
    num_good = sum(good_traces, 2); % per timepoint
    
    %Cutpoint
    % Heuristic cutoff only: number of retained traces x number of frames.
    % Does not trim the matrix passed to the downstream pipeline.
    score = num_good .* n;   % tradeoff: more traces × longer duration
    [~, optimal_point] = max(score);
    fprintf(('Suggested cutoff for ' + string(name) + ': %d timepoints\n'), optimal_point);
    
    %plot
    CumMissingFig =  figure('Name','Cumulative Missing ' +name);
    plot(n, num_good, 'k', 'LineWidth', 2);
    ylabel('# Good Traces')
    
    xlabel('Timepoint')
    title('Cumulative Missingness and Usable Traces')
    grid on
    
    xline(optimal_point, '--r', 'Suggested Cutoff');
   
    %Percent missing per trace
    percent_missing_per_trace = sum(isnan(data), 1) / numTime * 100;
    threshold = params.Thresh;
    
    %Split for colors
    passing = percent_missing_per_trace <= threshold & percent_missing_per_trace < 100;
    failing = ~passing;

     % Define consistent bin edges (every 5%)
    edges = 0:5:100;
    
    PassingHist = figure('Name',name + ' Missing Values Distribution');
    hold on;
    
    histogram(percent_missing_per_trace(passing), edges, 'FaceAlpha', 0.7);
    histogram(percent_missing_per_trace(failing), edges, 'FaceAlpha', 0.7);

    xline(threshold, '--r', 'Threshold', 'LineWidth', 2);
    xlim([0 100])
    xlabel('% Missing per Trace');
    ylabel('Number of Traces');
    title('Trace Missingness Distribution');

    num_pass = sum(passing);
    num_fail = sum(failing);
    
    legend({['Passing (n = ' num2str(num_pass) ')'],['Failing (n = ' num2str(num_fail) ')'], 'Threshold'});
    grid on;
    hold off;

    %Save Average Cluster Fig
    Utils.PlotLogic(params, (name + "_PointwiseMissingness"), CumMissingFig)
    
    %Save ClusterComposition Fig
    Utils.PlotLogic(params, (name + "_PassingHist"), PassingHist)
    end
