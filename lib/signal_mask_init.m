function c = signal_mask_init(blk, kind, p)
%SIGNAL_MASK_INIT Shared mask initialization of the lib_signal blocks.
%   c = signal_mask_init(gcb, kind, p): p = struct of the mask parameters. Resolves the data
%   types named in the mask (dictionary alias, built-in int8/uint8/int16/uint16 or a fixdt(...)
%   expression; 8 or 16 bit, bias 0), converts real-world parameters to stored integers (the
%   contents compute in int32 on stored integers), checks them, and sets the types of the
%   contents (input port, output conversion) unless the block is in the locked library.
%   Returns c, the constants the contents use (int32 / uint32 / logical). Also used by
%   lib_logic/Hysteresis (kind 'Hysteresis': thresholds exact in T, input type).
%   In the library itself (no dictionary) unresolvable types fall back to int16.
c = struct();
switch kind
    case 'RateLimiter'
        t = typ(p.T, blk); ts = rate(p.TaskRate, blk);
        c.RISE = int32(per_step(p.Rise, ts, t, 'Rise', blk));
        c.FALL = int32(per_step(p.Fall, ts, t, 'Fall', blk));
        c.ICSI = int32(si(p.IC, t, 'IC', blk));
        settype(blk, {'u', 'y_type'}, t.name);
    case 'LowPassPT1'
        t = typ(p.T, blk); ts = rate(p.TaskRate, blk);
        chk(isscalar(p.Tau) && p.Tau >= 0, blk, 'Tau must be a scalar >= 0.');
        n = round(p.Tau / ts) + 1;                                % a = Ts / (Tau + Ts) = 1/N
        chk(n <= 16384, blk, sprintf('Tau / TaskRate must be <= 16383 (is %g).', p.Tau / ts));
        chk(abs((n - 1) * ts - p.Tau) <= 0.05 * p.Tau, blk, sprintf(['Tau / TaskRate = %g rounds to %d ' ...
            '(time constant %g s, more than 5 %% off): choose Tau near a multiple of TaskRate.'], p.Tau / ts, n - 1, (n - 1) * ts));
        c.N = int32(n); c.XIC = int32(n * si(p.IC, t, 'IC', blk));
        settype(blk, {'u', 'y_type'}, t.name);
    case 'MovingAverage'
        t = typ(p.T, blk);
        chk(isscalar(p.N) && p.N == round(p.N) && p.N >= 2 && p.N <= 1024, blk, 'N must be an integer 2 .. 1024.');
        icsi = si(p.IC, t, 'IC', blk);
        c.N = int32(p.N); c.ICSI = int32(icsi); c.SIC = int32(p.N * icsi);
        settype(blk, {'u', 'y_type'}, t.name);
    case 'RangeCheck'
        t = typ(p.T, blk);
        lo = si(p.Lo, t, 'Lo', blk); hi = si(p.Hi, t, 'Hi', blk); si(p.Subst, t, 'Subst', blk);
        chk(lo <= hi, blk, 'Lo must be <= Hi.');
        settype(blk, {'u', 'subst', 'below_c', 'above_c'}, t.name);
    case 'GradientCheck'
        t = typ(p.T, blk); ts = rate(p.TaskRate, blk);
        chk(isscalar(p.MaxRate) && p.MaxRate >= 0, blk, 'MaxRate must be a scalar >= 0.');
        d = round(p.MaxRate * ts / t.s);                          % 0 only for MaxRate = 0 (any change is a fault)
        chk(d >= 1 || p.MaxRate == 0, blk, 'MaxRate * TaskRate is below one step of T: every change would be a fault.');
        c.MAXD = int32(min(d, t.hi - t.lo));                      % larger never trips: keep it in int32
        settype(blk, {'u'}, t.name);
    case 'Lookup1D'
        t = typ(p.T, blk); ty = typ(p.Ty, blk);
        chk(isvector(p.BP) && numel(p.BP) >= 2 && isequal(size(p.BP), size(p.TB)), blk, ...
            'BP and TB must be vectors of the same length (>= 2).');
        b = si(p.BP, t, 'BP', blk); chk(all(diff(b) > 0), blk, 'BP must be strictly increasing.');
        c.BPS = int32(b(:)'); c.TBS = int32(si(p.TB, ty, 'TB', blk)); c.TBS = c.TBS(:)';
        settype(blk, {'u', 'y_type'}, {t.name, ty.name});
    case 'Lookup2D'
        t1 = typ(p.T1, blk); t2 = typ(p.T2, blk); ty = typ(p.Ty, blk);
        chk(isvector(p.BP1) && numel(p.BP1) >= 2 && isvector(p.BP2) && numel(p.BP2) >= 2, blk, ...
            'BP1 and BP2 must be vectors with at least 2 elements.');
        chk(isequal(size(p.Table), [numel(p.BP1) numel(p.BP2)]), blk, ...
            sprintf('Table must be %d x %d (rows: BP1, columns: BP2).', numel(p.BP1), numel(p.BP2)));
        b1 = si(p.BP1, t1, 'BP1', blk); b2 = si(p.BP2, t2, 'BP2', blk);
        chk(all(diff(b1) > 0) && all(diff(b2) > 0), blk, 'BP1 and BP2 must be strictly increasing.');
        c.BP1S = int32(b1(:)'); c.BP2S = int32(b2(:)'); c.TBL = int32(si(p.Table, ty, 'Table', blk));
        settype(blk, {'u1', 'u2', 'y_type'}, {t1.name, t2.name, ty.name});
    case 'Hysteresis'                                         % lib_logic: thresholds exact in T
        t = typ(p.T, blk);
        chk(si(p.Off, t, 'Off', blk) <= si(p.On, t, 'On', blk), blk, 'Off must be <= On.');
        settype(blk, {'u', 'above_on_c', 'above_off_c'}, t.name);
    case 'LinearScale'
        t = typ(p.T, blk); ty = typ(p.Ty, blk);
        off = si(p.Offset, struct('s', t.s, 'lo', -65535, 'hi', 65535, 'name', t.name), 'Offset', blk);
        chk(isscalar(p.Gain) && p.Gain ~= 0, blk, 'Gain must be a non-zero scalar.');
        [gn, gd] = ratlim(abs(p.Gain) * t.s / ty.s, 8192, 65535, 'Gain', blk);
        c.OFF = int32(off); c.GN = uint32(gn); c.GD = uint32(gd); c.NEG = p.Gain < 0;
        c.YLO = int32(ty.lo); c.YHI = int32(ty.hi);
        settype(blk, {'u', 'y_type'}, {t.name, ty.name});
    case 'PI'
        t = typ(p.T, blk); ty = typ(p.Ty, blk); ts = rate(p.TaskRate, blk);
        chk(isscalar(p.Kp) && p.Kp >= 0 && isscalar(p.Ki) && p.Ki >= 0, blk, 'Kp and Ki must be scalars >= 0.');
        [c.KPN, c.KPD] = gain(p.Kp * t.s / ty.s, 8192, 65535, 'Kp', blk);
        [c.KIN, c.KID] = gain(p.Ki * ts * t.s / ty.s, 4096, 16384, 'Ki * TaskRate', blk);
        [c.YMIN, c.YMAX] = limits(p.YMin, p.YMax, ty, blk);
        c.AMIN = c.YMIN * int32(c.KID); c.AMAX = c.YMAX * int32(c.KID);
        settype(blk, {'e', 'y_type'}, {t.name, ty.name});
    case 'LimitedIntegrator'
        t = typ(p.T, blk); ty = typ(p.Ty, blk); ts = rate(p.TaskRate, blk);
        chk(isscalar(p.K) && p.K > 0, blk, 'K must be a scalar > 0.');
        [c.KN, c.KD] = gain(p.K * ts * t.s / ty.s, 4096, 16384, 'K * TaskRate', blk);
        [lo, hi] = limits(p.Lo, p.Hi, ty, blk); ic = int32(si(p.IC, ty, 'IC', blk));
        chk(ic >= lo && ic <= hi, blk, 'IC must lie in [Lo, Hi].');
        c.AMIN = lo * int32(c.KD); c.AMAX = hi * int32(c.KD); c.AIC = ic * int32(c.KD);
        settype(blk, {'u', 'y_type'}, {t.name, ty.name});
    case 'SignalQualifier'
        t = typ(p.T, blk); ts = rate(p.TaskRate, blk);
        chk(isscalar(p.Timeout) && p.Timeout > 0, blk, 'Timeout must be a scalar > 0.');
        chk(isscalar(p.Hold) && p.Hold >= 0, blk, 'Hold must be a scalar >= 0.');
        to = steps(p.Timeout, ts); toh = to + steps(p.Hold, ts);  % rounded up from the physical time
        chk(toh <= 65534, blk, sprintf('(Timeout + Hold) / TaskRate must be <= 65534 steps (is %d).', toh));
        c.TOT = uint16(to); c.TOH = uint16(toh); c.SUBST = int32(si(p.Subst, t, 'Subst', blk));
        settype(blk, {'u', 'y_type'}, t.name);
    otherwise
        error('lib_signal:kind', 'Unknown block kind %s.', kind);
end
end

function t = typ(name, blk)
% type name -> struct name, s (slope), lo, hi (stored integer range)
name = strtrim(char(name)); nt = [];
bi = struct('int8', [1 8], 'uint8', [0 8], 'int16', [1 16], 'uint16', [0 16]);
if isfield(bi, name), nt = fixdt(bi.(name)(1), bi.(name)(2), 0);
elseif startsWith(name, 'fixdt(')
    nt = eval(name);    % a fixdt expression typed in the model's own mask, as Simulink evaluates data type strings
else
    try
        nt = slResolve(name, blk);
        while isa(nt, 'Simulink.AliasType'), nt = slResolve(nt.BaseType, blk); end
    catch
        if strcmp(get_param(bdroot(blk), 'BlockDiagramType'), 'library'), nt = fixdt(1,16,0);   % library: no dictionary
        else, error('lib_signal:type', '%s: cannot resolve data type "%s".', blk, name); end
    end
end
chk(isa(nt, 'Simulink.NumericType') && contains(nt.DataTypeMode, 'Fixed-point') && any(nt.WordLength == [8 16]) ...
    && nt.Bias == 0, blk, sprintf('"%s" must be an 8- or 16-bit integer / fixed-point type with bias 0.', name));
sg = strcmp(nt.Signedness, 'Signed'); wl = nt.WordLength;
t = struct('name', name, 's', nt.Slope, 'lo', -sg * 2^(wl-1), 'hi', 2^(wl-sg) - 1);
end

function q = si(v, t, what, blk)
% real-world value(s) -> stored integer(s); must be representable and in range
chk(isnumeric(v) && isreal(v) && ~isempty(v), blk, sprintf('%s must be numeric.', what));
q = v / t.s;
chk(all(abs(q - round(q)) <= 1e-9 * max(1, abs(q)), 'all'), blk, ...
    sprintf('%s is not a multiple of the step %g of %s.', what, t.s, t.name));
q = round(q);
chk(all(q >= t.lo & q <= t.hi, 'all'), blk, sprintf('%s is outside the range of %s.', what, t.name));
end

function ts = rate(ts, blk)
chk(isscalar(ts) && ts > 0, blk, 'TaskRate must be a scalar > 0.');
end

function n = steps(x, ts)
% time [s] -> whole task steps, rounded up (an exact multiple, within 1e-6 steps, is not rounded up)
n = ceil(round(x / ts * 1e6) / 1e6);
end

function n = per_step(r, ts, t, what, blk)
% rate [unit/s] -> stored integers per step (rounded, >= 1)
chk(isscalar(r) && r > 0, blk, sprintf('%s must be a scalar > 0.', what));
n = round(r * ts / t.s);
chk(n >= 1, blk, sprintf('%s * TaskRate is below one step of %s.', what, t.name));
n = min(n, 65535);
end

function [lo, hi] = limits(a, b, ty, blk)
lo = int32(si(a, ty, 'lower limit', blk)); hi = int32(si(b, ty, 'upper limit', blk));
chk(lo < hi, blk, 'The lower limit must be below the upper limit.');
end

function [n, d] = gain(g, nmax, dmax, what, blk)
% g >= 0 as n / d (g = 0: 0 / 1)
if g == 0, n = uint32(0); d = uint32(1); return; end
[n, d] = ratlim(g, nmax, dmax, what, blk); n = uint32(n); d = uint32(d);
end

function [n, d] = ratlim(g, nmax, dmax, what, blk)
% best continued-fraction approximation n/d of g > 0 with n <= nmax, d <= dmax; rel. error < 1e-4
h = [0 1]; k = [1 0]; x = g; n = 0; d = 1;
for it = 1:40
    a = floor(x); hn = a * h(2) + h(1); kn = a * k(2) + k(1);
    if hn > nmax || kn > dmax
        % next convergent too large: best semiconvergent (a' < a) within the limits, if closer
        ap = min(floor((nmax - h(1)) / h(2)), floor((dmax - k(1)) / k(2)));   % h(2) = 0: Inf
        if ap >= 1
            hs = ap * h(2) + h(1); ks = ap * k(2) + k(1);
            if abs(hs/ks - g) < abs(n/d - g), n = hs; d = ks; end
        end
        break;
    end
    n = hn; d = kn; h = [h(2) hn]; k = [k(2) kn];
    if x == a || abs(n/d - g) <= 1e-12 * g, break; end
    x = 1 / (x - a);
end
chk(n > 0 && abs(n/d - g) <= 1e-4 * g, blk, sprintf(['%s (%g in output steps per input step) cannot be ' ...
    'represented as n/d with n <= %d, d <= %d within 1e-4: choose other data types.'], what, g, nmax, dmax));
end

function settype(blk, paths, names)
% OutDataTypeStr of the contents (Inport, output conversion, constant); skipped in the locked library
bd = bdroot(blk);
if strcmp(get_param(bd, 'BlockDiagramType'), 'library') && strcmp(get_param(bd, 'Lock'), 'on'), return; end
if ischar(names), names = repmat({names}, 1, numel(paths)); end
for k = 1:numel(paths)
    q = [blk '/' paths{k}];
    if ~strcmp(get_param(q, 'OutDataTypeStr'), names{k}), set_param(q, 'OutDataTypeStr', names{k}); end
end
end

function chk(ok, blk, msg)
if ~ok, error('lib_signal:param', '%s: %s', blk, msg); end
end
