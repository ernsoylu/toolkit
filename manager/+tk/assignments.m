function [a, fit] = assignments(p, board)
%ASSIGNMENTS Pin assignments of one board, checked against its pin rules (docs/manager_design.md section 6)
%   and completed with defaults; errors (toolkit:invalid) name the field.
%   a:   struct array, one per assigned interface: name, kind, pin, onboard (resource name or ''),
%        pull, invert, swap, vref_mv, adc (channel or []), pwm (tk.pwm + slice, chan; [] if not
%        PWMO), pio ([block sm] of a CNT / ENC, else []), field
%   An entry has a pin (a free board pin, GP<n>) or onboard (an on-board resource of the board,
%   whose pin is reserved for it).
%   fit: @(kind) pins of the board that fit an interface of that kind
b = tk.boards(board);
inp = b.gpio;
fit = @(kind) pins_for(tk.kinds(kind).pins, b, inp);
a = struct('name', {}, 'kind', {}, 'pin', {}, 'onboard', {}, 'pull', {}, 'invert', {}, 'swap', {}, ...
    'vref_mv', {}, 'adc', {}, 'pwm', {}, 'pio', {}, 'field', {});
if ~isfield(p, 'assign') || ~isfield(p.assign, board), return; end
s = p.assign.(board);
ifaces = cellfun(@(i) i.name, p.interfaces, 'UniformOutput', false);
used = containers.Map('KeyType', 'double', 'ValueType', 'char');
for n = fieldnames(s)'
    f = sprintf('assign.%s.%s', board, n{1});
    i = find(strcmp(ifaces, n{1}), 1);
    if isempty(i), bad('%s: no interface "%s"', f, n{1}); end
    kd = tk.kinds(p.interfaces{i}.kind);
    if ~strcmp(b.target, 'rp2040')
        error('toolkit:notImplemented', '%s: %s target: not implemented yet, models and wrapper are ready.', f, upper(b.target));
    end
    x = s.(n{1});
    if ~isstruct(x) || ~isscalar(x), bad('%s: must be an object', f); end
    u = setdiff(fieldnames(x), [{'pin'; 'onboard'}; kd.aset(:, 1)]);
    if ~isempty(u), bad('%s.%s: unknown field (kind %s takes pin or onboard%s)', f, u{1}, kd.name, sprintf(', %s', kd.aset{:, 1})); end
    ob = '';
    if isfield(x, 'onboard')
        if isfield(x, 'pin'), bad('%s: pin and onboard both given (one or the other)', f); end
        ob = x.onboard;
        j = find(strcmp({b.resources.name}, ob), 1);
        if ~ischar(ob) || isempty(j)
            bad('%s.onboard: board %s has no on-board %s (it has: %s)', f, board, pin_text(ob), ...
                strjoin([{b.resources.name} repmat({'none'}, 1, isempty(b.resources))], ', '));
        end
        if ~any(strcmp(b.resources(j).kinds, kd.name))
            bad('%s.onboard: the on-board %s of board %s can be %s, not %s', f, ob, board, ...
                strjoin([b.resources(j).kinds repmat({'no interface'}, 1, isempty(b.resources(j).kinds))], ' / '), kd.name);
        end
        pin = b.resources(j).pins;
    else
        if ~isfield(x, 'pin'), bad('%s.pin: missing', f); end
        ok = fit(kd.name);
        if isempty(ok)
            bad('%s: no pin of board %s can provide kind %s (no DAC)', f, board, kd.name);
        end
        pin = x.pin;
        j = find(arrayfun(@(r) isnumeric(pin) && isscalar(pin) && any(r.pins == pin), b.resources), 1);
        if ~isempty(j)
            bad('%s.pin: GP%d is the on-board %s of board %s: toolkit io assign %s onboard:%s', f, pin, ...
                b.resources(j).name, board, n{1}, b.resources(j).name);
        end
        if ~isnumeric(pin) || ~isscalar(pin) || ~any(pin == ok)
            bad('%s.pin: %s does not fit kind %s on board %s (allowed: %s)', f, pin_text(pin), kd.name, board, tk.pin_ranges(ok));
        end
    end
    r = struct('name', n{1}, 'kind', kd.name, 'pin', pin, 'onboard', ob, 'pull', 'none', 'invert', false, ...
        'swap', false, 'vref_mv', b.vref_mv, 'adc', [], 'pwm', [], 'pio', [], 'field', f);
    for k = 1:size(kd.aset, 1)
        key = kd.aset{k, 1};
        if ~isfield(x, key), continue; end
        v = x.(key);
        g = [f '.' key];
        if iscell(kd.aset{k, 2})
            if ~ischar(v) || ~any(strcmp(v, kd.aset{k, 2})), bad('%s: must be one of %s', g, strjoin(kd.aset{k, 2}, ' / ')); end
        elseif strcmp(kd.aset{k, 2}, 'logical')
            if ~islogical(v) || ~isscalar(v), bad('%s: must be true or false', g); end
        elseif ~isnumeric(v) || ~isscalar(v) || v ~= round(v) || v < kd.aset{k, 4} || v > kd.aset{k, 5}
            bad('%s: must be a whole number in [%g, %g]', g, kd.aset{k, 4}, kd.aset{k, 5});
        end
        r.(key) = v;
    end
    own = pin;
    if strcmp(kd.pins, 'enc'), own = [pin pin + 1]; end
    for q = own
        if isKey(used, q), bad('%s.pin: GP%d is already used by %s', f, q, used(q)); end
        used(q) = n{1};
    end
    if strcmp(kd.pins, 'adc'), r.adc = pin - 26; end
    if strcmp(kd.name, 'PWMO')
        c = tk.pwm(p.interfaces{i}.freq, b.clk_sys_hz, sprintf('interfaces{%d}.freq', i));
        c.slice = bitand(bitshift(pin, -1), 7);
        c.chan = bitand(pin, 1);
        c.freq = p.interfaces{i}.freq;
        r.pwm = c;
    end
    a(end+1) = r; %#ok<AGROW>
end
% PWMI: all inputs together within the board's edge budget (2 edges per period)
pw = a(strcmp({a.kind}, 'PWMI'));
if ~isempty(pw)
    mf = cellfun(@(n) p.interfaces{strcmp(ifaces, n)}.max_freq, {pw.name});
    if 2 * sum(mf) > b.pwmi_budget
        bad('%s.pin: PWMI inputs together reach %g edges/s (2 x max_freq each), above the %d edges/s of board %s', ...
            pw(end).field, 2 * sum(mf), b.pwmi_budget, board);
    end
end
a = pio_alloc(a, b, board);
% PWM: one interface per slice channel (GPn and GPn+16 share one), one frequency per slice
w = a(strcmp({a.kind}, 'PWMO'));
for k = 1:numel(w)
    for j = 1:k-1
        if w(j).pwm.slice ~= w(k).pwm.slice, continue; end
        if w(j).pwm.chan == w(k).pwm.chan
            ab = 'AB';
            bad('%s.pin: GP%d and GP%d (%s) are the same PWM channel (slice %d %s)', w(k).field, w(k).pin, ...
                w(j).pin, w(j).name, w(k).pwm.slice, ab(w(k).pwm.chan + 1));
        end
        if w(j).pwm.freq ~= w(k).pwm.freq
            bad('%s.pin: GP%d shares PWM slice %d with %s (GP%d) at another frequency (%g Hz vs %g Hz)', ...
                w(k).field, w(k).pin, w(k).pwm.slice, w(j).name, w(j).pin, w(k).pwm.freq, w(j).pwm.freq);
        end
    end
end
end

function a = pio_alloc(a, b, board)
% CNT / ENC -> [PIO block, state machine]. A block has 4 state machines and 32 program slots: ENC
% takes 24 (at offset 0), CNT 8; the status light holds state machine 0 and 4 slots of PIO0.
% Picks the first split of ENC / CNT counts over the two blocks that fits.
k = find(ismember({a.kind}, {'CNT', 'ENC'}));
if isempty(k), return; end
isE = strcmp({a(k).kind}, 'ENC');
ne = sum(isE); nc = sum(~isE);
res = [~isempty(b.ws2812) 0];
fits = @(e, c, blk) e + c <= 4 - res(blk) && 24 * (e > 0) + 8 * (c > 0) + 4 * res(blk) <= 32;
for e0 = 0:ne
    for c0 = 0:nc
        if fits(e0, c0, 1) && fits(ne - e0, nc - c0, 2)
            sm = res;                                          % next free state machine per block
            n = [e0 c0];                                       % ENC / CNT still to place in PIO0
            for j = [k(isE) k(~isE)]
                t = 1 + strcmp(a(j).kind, 'CNT');
                blk = 2 - (n(t) > 0);
                n(t) = n(t) - (blk == 1);
                a(j).pio = [blk - 1, sm(blk)];
                sm(blk) = sm(blk) + 1;
            end
            return
        end
    end
end
bad(['%s.pin: %d ENC + %d CNT do not fit the PIO of board %s (%d state machines; per block of 4: ' ...
    'ENC 24 and CNT 8 of 32 program slots%s)'], a(k(end)).field, ne, nc, board, 8 - res(1), ...
    repmat(', the status light takes PIO0 state machine 0 and 4 slots', 1, res(1)));
end

function q = pins_for(cls, b, inp)
switch cls
    case 'in',  q = inp;
    case 'out', q = b.gpio;
    case 'adc', q = b.adc;
    case 'enc', q = inp(ismember(inp + 1, inp));
    otherwise,  q = [];
end
end

function t = pin_text(x)
if isnumeric(x) && isscalar(x), t = sprintf('GP%g', x); else, t = jsonencode(x); end
end

function bad(varargin)
throwAsCaller(MException('toolkit:invalid', varargin{:}));
end
