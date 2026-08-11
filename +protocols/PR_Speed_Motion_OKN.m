classdef PR_Speed_Motion_OKN < handle

    properties (Access = public)
        Iti          double = 1;
        startTime    double = 0;
        itiStart     double = 0;
    end

    properties (SetAccess = private)
        winPtr;
        state           double = 0;
        error           double = 0;
        %*********
        hGrating = [];     % stimuli.DriftGrating
        %*********
        S;
        P;
        trialsList;
        %*********
        noiseStim = 0;        % 1/2 toggled per trial -> direction
        speedDegPerSec = 0;   % this trial's drift speed
        %*******
        NoiseHistory = [];
        FrameCount = 0;
        MaxFrame = (120*20);
        TrialDur = 0;
        %**********************************
        D = struct;
    end

    methods (Access = public)
        function obj = PR_Speed_Motion_OKN(winPtr)
            obj.winPtr = winPtr;
            obj.trialsList = [];
        end

        function state = get_state(obj)
            state = obj.state;
        end

        function initFunc(obj, S, P)
            obj.trialsList = [];
            obj.NoiseHistory = zeros(obj.MaxFrame, 2);

            fprintf('Creating drifting grating stimulus... ');
            obj.hGrating = stimuli.DriftGrating(obj.winPtr);
            obj.hGrating.pixperdeg = S.pixPerDeg;
            obj.hGrating.bkgd = P.bkgd;
            if isinf(P.noiseradius)
                obj.hGrating.radius = Inf;
                obj.hGrating.screenRect = S.screenRect;
            else
                obj.hGrating.radius = round(P.noiseradius * S.pixPerDeg);
                obj.hGrating.position = S.centerPix;
            end
            fprintf('Done\n');
        end

        function closeFunc(obj)
            if ~isempty(obj.hGrating)
                obj.hGrating.CloseUp();
            end
        end

        function generate_trialsList(obj, S, P)
            obj.trialsList = [];
        end

        function P = next_trial(obj, S, P)
            obj.S = S;
            obj.P = P;
            obj.error = 0;
            obj.FrameCount = 0;

            if (P.trialdur < 20)
                obj.TrialDur = P.trialdur;
            else
                obj.TrialDur = 20;
            end

            if (obj.noiseStim == 1)
                obj.noiseStim = 2;
            else
                obj.noiseStim = 1;
            end

            % Random speed from log2 ladder off the base speed
            % e.g. base 5, speednum 5 -> 5, 10, 20, 40, 80 deg/s
            obj.speedDegPerSec = P.speedBase * 2^(randi(P.speednum) - 1);

            % Same direction convention as PR_BinaryNoiseOKN:
            % noiseStim==1 -> direction=+1 -> rightward motion
            if obj.noiseStim == 1
                obj.hGrating.direction = 1;
            else
                obj.hGrating.direction = -1;
            end
            obj.hGrating.speedDegPerSec = obj.speedDegPerSec;

            % Push current GUI parameter values into the stimulus so edits
            % take effect on the next trial (texture is rebuilt per trial)
            obj.hGrating.cpd = P.spf;
            obj.hGrating.dutyCycle = P.dutyCycle;
            obj.hGrating.matchMeanLum = logical(P.matchMeanLum);
            obj.hGrating.contrastLevel = P.contrastLevel;
            obj.hGrating.bkgd = P.bkgd;

            obj.hGrating.beforeTrial();  % rebuild texture + reset drift clock

            obj.NoiseHistory(:,:) = 0;
        end

        function [FP,TS] = prep_run_trial(obj)
            obj.state = 0;
            obj.error = 0;
            FP(1).states = 1;
            FP(1).col = 'b-';
            FP(2).states = 2;
            FP(2).col = 'r';
            FP(3).states = 3;
            FP(3).col = 'g';
            TS = 1:3;
            obj.startTime = GetSecs();
            obj.Iti = obj.P.iti;
        end

        function updateNoise(obj, xx, yy, currentTime)
            if (obj.FrameCount < obj.MaxFrame)
                obj.hGrating.beforeFrame(currentTime);
                obj.FrameCount = obj.FrameCount + 1;
                obj.NoiseHistory(obj.FrameCount,2) = obj.noiseStim;
            end
        end

        function keepgoing = continue_run_trial(obj, screenTime)
            keepgoing = 0;
            if (obj.state < 4)
                keepgoing = 1;
            end
            if (obj.FrameCount)
                obj.NoiseHistory(obj.FrameCount,1) = screenTime;
            end
        end

        function drop = state_and_screen_update(obj, currentTime, x, y)
            drop = 0;
            if (obj.state == 0)
                obj.state = 1;
            end
            %******* Single reward delivered at trial completion
            if (obj.state < 4) && (currentTime > obj.startTime + obj.TrialDur)
                obj.state = 4;
                obj.itiStart = GetSecs();
                drop = 1;
            end

            obj.updateNoise(NaN, NaN, currentTime);
        end

        function Iti = end_run_trial(obj)
            Iti = obj.Iti - (GetSecs() - obj.itiStart);
        end

        function plot_trace(obj, handles)
            h = handles.EyeTrace;
            set(h, 'NextPlot', 'Replace');
            if isinf(obj.P.noiseradius)
                r = 20;  % nominal ring for full-field display
            else
                r = obj.P.noiseradius;
            end
            plot(h,r*cos(0:.01:1*2*pi), r*sin(0:.01:1*2*pi), '-k');
            set(h, 'NextPlot', 'Add');
        end

        function PR = end_plots(obj, P, A)
            PR = struct();
            PR.error = obj.error;
            if obj.FrameCount == 0
                PR.NoiseHistory = [];
            else
                PR.NoiseHistory = obj.NoiseHistory(1:obj.FrameCount,:);
            end
            PR.noiseStim = obj.noiseStim;
            PR.speedDegPerSec = obj.speedDegPerSec;
            % Log the luminance levels actually displayed this trial --
            % under matchMeanLum these depend on duty cycle (and clipping)
            PR.dutyCycle = obj.hGrating.dutyCycle;
            PR.matchMeanLum = obj.hGrating.matchMeanLum;
            PR.lightLevel = obj.hGrating.lightLevel;
            PR.darkLevel = obj.hGrating.darkLevel;

            obj.D.error(A.j) = obj.error;
        end
    end
end