classdef DriftGrating < handle
    % Square-wave drifting grating with adjustable duty cycle.
    % Luminance is stated explicitly:
    %   dutyCycle = fraction of each spatial period that is LIGHT
    %       0.15 -> 15% light / 85% dark
    %       0.85 -> 85% light / 15% dark
    %   matchMeanLum = true:
    %       light/dark levels are solved so the space-averaged luminance
    %       equals bkgd at every duty cycle, holding RMS contrast constant
    %       at the 50/50 value implied by contrastLevel. 
    %   matchMeanLum = false:
    %       fixed levels bkgd +/- amplitude regardless of duty cycle, so
    %       mean luminance covaries with duty cycle.
    %
    % contrastLevel follows the BinaryNoise convention: at bkgd = 0.5 and
    % dutyCycle = 0.5, amplitude = contrastLevel/2 (e.g. 96/255 -> +/-48/255).
    % Drawn opaque with no alpha blend.
    %
  

    properties
        % [x, y] (pixels) -- center of stimulus (finite radius only)
        position        double = [0.0, 0.0];
        % radius of aperture (pixels); use Inf for full-field
        radius          double = Inf;
        % spatial frequency (cycles/deg)
        cpd             double = 0.2;
        % fraction of each period that is light (0-1)
        dutyCycle       double = 0.5;
        % true: hold mean luminance at bkgd across duty cycles (RMS-matched)
        % false: fixed light/dark levels, mean drifts with duty cycle
        matchMeanLum    logical = true;
        % contrast: BinaryNoise convention (see header)
        contrastLevel   double = 96/255;
        % background/mean gray level, normalized 0-1
        bkgd            double = 0.5;
        % drift speed (deg/s)
        speedDegPerSec  double = 10;
        % drift direction: +1 = rightward, -1 = leftward (relative to viewer)
        direction       double = 1;
        % set non-zero to use for period computation
        pixperdeg       double = 0;
        % Fallback viewing geometry, only used when pixperdeg is 0
        screenWidthCm     double = 60;
        screenDistanceCm  double = 75;
        % fixed tile width, in multiples of screen width (rounded up to
        % an integer number of spatial periods)
        tileWidthMultiplier double = 2;
        % Required when radius is Inf
        screenRect = [];
    end

    properties (SetAccess = private)
        % Actual levels used this trial (readable by the protocol for logging)
        lightLevel      double = NaN;
        darkLevel       double = NaN;
    end

    properties (Access = private)
        winPtr;
        tex;
        texRect;
        destRect;
        tileWidthPix;
        periodPix;
        pixPerDegActual;
        trialStartTime;
    end

    methods
        function obj = DriftGrating(winPtr, varargin)
            obj.winPtr = winPtr;
            obj.tex = [];
            obj.texRect = [];
            obj.destRect = [];

            if nargin == 1
                return
            end

            p = inputParser();
            p.StructExpand = true;
            p.CaseSensitive = false;
            p.addParameter('position', obj.position, @isfloat);
            p.addParameter('radius', obj.radius, @isfloat);
            p.addParameter('cpd', obj.cpd, @isfloat);
            p.addParameter('dutyCycle', obj.dutyCycle, @isfloat);
            p.addParameter('matchMeanLum', obj.matchMeanLum, @islogical);
            p.addParameter('contrastLevel', obj.contrastLevel, @isfloat);
            p.addParameter('bkgd', obj.bkgd, @isfloat);
            p.addParameter('speedDegPerSec', obj.speedDegPerSec, @isfloat);
            p.addParameter('direction', obj.direction, @isfloat);
            p.addParameter('pixperdeg', obj.pixperdeg, @isfloat);
            p.addParameter('screenWidthCm', obj.screenWidthCm, @isfloat);
            p.addParameter('screenDistanceCm', obj.screenDistanceCm, @isfloat);
            p.addParameter('tileWidthMultiplier', obj.tileWidthMultiplier, @isfloat);
            p.addParameter('screenRect', obj.screenRect);

            try
                p.parse(varargin{:});
            catch ME
                warning(ME.identifier, 'driftgrating: %s', ME.message);
                return;
            end

            f = fieldnames(p.Results);
            for i = 1:numel(f)
                obj.(f{i}) = p.Results.(f{i});
            end
        end

        function beforeTrial(obj)
            % Called by the trial controller at the start of each trial.
            % Rebuilds the (small) texture from current parameter values 
            obj.updateTextures();
            obj.trialStartTime = GetSecs;
        end

        function beforeFrame(obj, vbl)
            if nargin < 2 || isempty(vbl)
                vbl = GetSecs;
            end
            obj.drawGrating(vbl);
        end

        function afterFrame(obj)
        end

        function updateTextures(obj)
            obj.CloseUp();

            if isinf(obj.radius)
                if isempty(obj.screenRect)
                    disp('Must define screenRect to DriftGrating class for Inf radius');
                    return;
                end
                screenXpixels = obj.screenRect(3);
                screenYpixels = obj.screenRect(4);
            else
                % Finite radius: square aperture of side 2*radius centered
                % on position (uniform contrast -- no Gaussian envelope)
                screenXpixels = 2 * floor(obj.radius);
                screenYpixels = 2 * floor(obj.radius);
            end

            if (obj.pixperdeg > 0)
                obj.pixPerDegActual = obj.pixperdeg;
            else
                pixPerCm = obj.screenRect(3) / obj.screenWidthCm;
                degPerCm = 2 * atand(1 / (2 * obj.screenDistanceCm));
                obj.pixPerDegActual = pixPerCm / degPerCm;
            end

            % Spatial period in pixels
            obj.periodPix = round(obj.pixPerDegActual / obj.cpd);
            if obj.periodPix < 2
                obj.periodPix = 2;
            end

            % Light/dark pixel counts within one period
            lightPix = round(obj.dutyCycle * obj.periodPix);
            lightPix = min(max(lightPix, 0), obj.periodPix);
            dutyActual = lightPix / obj.periodPix;  % after pixel rounding

            % ----- Luminance levels -----
            % Baseline amplitude at 50/50 (BinaryNoise convention at any bkgd)
            amp = obj.contrastLevel * min(obj.bkgd, 1 - obj.bkgd);
            if obj.matchMeanLum && dutyActual > 0 && dutyActual < 1
                % Hold mean at bkgd; hold RMS contrast at the 50/50 value.
                % Deviations: light = +(1-d)*delta, dark = -d*delta
                % RMS = delta*sqrt(d*(1-d)); at d=0.5 with delta=2a, RMS = a.
                delta = amp / sqrt(dutyActual * (1 - dutyActual));
                % Clip so levels stay within [0,1]
                deltaMax = min((1 - obj.bkgd) / (1 - dutyActual), ...
                                obj.bkgd / dutyActual);
                if delta > deltaMax
                    fprintf(['DriftGrating: requested RMS contrast not ', ...
                        'achievable at duty %.2f with mean %.2f; ', ...
                        'clipping (RMS reduced %.0f%%).\n'], dutyActual, ...
                        obj.bkgd, 100 * (1 - deltaMax / delta));
                    delta = deltaMax;
                end
                obj.lightLevel = obj.bkgd + (1 - dutyActual) * delta;
                obj.darkLevel  = obj.bkgd - dutyActual * delta;
            else
                % Fixed levels; mean luminance covaries with duty cycle
                obj.lightLevel = obj.bkgd + amp;
                obj.darkLevel  = obj.bkgd - amp;
            end

            % ----- Build one-period luminance row, tile it -----
            periodRow = [obj.lightLevel * ones(1, lightPix), ...
                         obj.darkLevel  * ones(1, obj.periodPix - lightPix)];

            nPeriods = ceil(obj.tileWidthMultiplier * screenXpixels / obj.periodPix);
            obj.tileWidthPix = nPeriods * obj.periodPix;
            gratingImg = repmat(periodRow, 1, nPeriods);   % 1 x tileWidthPix

            % 1-pixel-tall texture; DrawTexture stretches it to full height
            % (all rows identical, so vertical scaling is exact)
            obj.tex = Screen('MakeTexture', obj.winPtr, gratingImg);
            obj.texRect = [0 0 obj.tileWidthPix 1];

            if isinf(obj.radius)
                obj.destRect = [0 0 screenXpixels screenYpixels];
            else
                obj.destRect = kron([1,1], obj.position) + kron(obj.radius, [-1, -1, +1, +1]);
            end
        end

        function CloseUp(obj)
            if ~isempty(obj.tex)
                Screen('Close', obj.tex);
                obj.tex = [];
            end
        end
    end

    methods
        function drawGrating(obj, vbl)
            if isempty(obj.tex)
                return;
            end

            if isempty(obj.trialStartTime)
                obj.trialStartTime = vbl;
            end

            elapsed = vbl - obj.trialStartTime;
            driftSpeedPixSec = obj.speedDegPerSec * obj.pixPerDegActual;
            % NEGATIVE direction so that direction = +1 is rightward, -1 is
            % leftward 
            xOffset = mod(-obj.direction * driftSpeedPixSec * elapsed, obj.tileWidthPix);

            screenXpixels = obj.destRect(3) - obj.destRect(1);

            remainder = obj.tileWidthPix - xOffset;
            if remainder >= screenXpixels
                srcRect = [xOffset, 0, xOffset + screenXpixels, 1];
                Screen('DrawTexture', obj.winPtr, obj.tex, srcRect, obj.destRect, 0, 0);
            else
                d1 = [obj.destRect(1), obj.destRect(2), obj.destRect(1) + remainder, obj.destRect(4)];
                s1 = [xOffset, 0, obj.tileWidthPix, 1];
                Screen('DrawTexture', obj.winPtr, obj.tex, s1, d1, 0, 0);

                d2 = [obj.destRect(1) + remainder, obj.destRect(2), obj.destRect(3), obj.destRect(4)];
                s2 = [0, 0, screenXpixels - remainder, 1];
                Screen('DrawTexture', obj.winPtr, obj.tex, s2, d2, 0, 0);
            end
        end
    end
end