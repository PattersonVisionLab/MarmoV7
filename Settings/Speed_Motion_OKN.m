function [S,P] = Speed_Motion_OKN()
%%%% NECESSARY VARIABLES FOR GUI
%%%% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% LOAD THE RIG SETTINGS, THESE HOLD CRUCIAL VARIABLES SPECIFIC TO THE RIG,
% IF A CHANGE IS MADE TO THE RIG, CHANGE THE RIG SETTINGS FUNCTION IN
% SUPPORT FUNCTIONS
S = MarmoViewRigSettings();
% NOTE THE MARMOVIEW VERSION USED FOR THIS SETTINGS FILE, IF AN ERROR, IT
% MIGHT BE A VERSION PROBLEM
S.MarmoViewVersion = '7';
% PARAMETER DESCRIBING TRIAL NUMBER TO STOP TASK
S.finish = 200;
% PROTOCOL PREFIX
S.protocol = 'Speed_Motion_OKN';
S.protocol_class = ['protocols.PR_',S.protocol];
S.TimeSensitive = 1:7;
% Define Banner text to identify the experimental protocol
S.protocolTitle = 'Speed motion OKN';
%%%%% END OF NECESSARY VARIABLES %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%% PARAMETERS -- VARIABLES FOR TASK, CAN CHANGE WHILE RUNNING %%%%%%%%%
% Reward setting -- one drop delivered at trial completion (see PR file)
P.rewardNumber = 1;
S.rewardNumber = 'Number of juice pulses to deliver:';
P.CycleBackImage = 10;
S.CycleBackImage = 'If def, backimage every # trials:';
%******* trial timing
P.trialdur = 10;
S.trialdur = 'Trial Duration (s):';
P.iti = 0.5;
S.iti = 'Duration of intertrial interval (s):';
if S.use8Bit
    P.bkgd = 127;
else
    P.bkgd = 0.5;
end
S.bkgd = 'Background / mean gray (0-1):';
% Gaze indicator
P.eyeRadius = 1.5;
S.eyeRadius = 'Gaze indicator radius (degrees):';
P.eyeIntensity = 5;
S.eyeIntensity = 'Indicator intensity:';
P.showEye = 0;
S.showEye = 'Show the gaze indicator? (0 or 1):';
%***** stimulus field extent (Inf = full field) *****
P.noiseradius = Inf;
S.noiseradius = 'Stimulus radius (dva); use Inf for full field:';
%***** grating parameters *****
P.spf = 0.2;
S.spf = 'Spat freq (cyc/deg):';
P.dutyCycle = 0.5;
S.dutyCycle = 'Fraction of period that is LIGHT (0-1):';
P.matchMeanLum = 1;
S.matchMeanLum = 'Hold mean lum at bkgd across duty cycles? (0 or 1):';
P.contrastLevel = 96/255;
S.contrastLevel = 'Contrast (0-1, BinaryNoise convention):';
%***** speed parameterization: log2 ladder off base speed *******
% base 5, speednum 5 -> 5, 10, 20, 40, 80 deg/s
P.speedBase = 5;
S.speedBase = 'Base drift speed (deg/s):';
P.speednum = 5;
S.speednum = 'Number of speeds, log2 scale from base:';