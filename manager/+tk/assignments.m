function [a, fit] = assignments(p, board)
%ASSIGNMENTS Pin assignments of one board, checked against its pin rules (next_steps.md section 6)
%   and completed with defaults; errors (toolkit:invalid) name the field.
%   a:   struct array, one per assigned interface: name, kind, pin, pull, invert, swap, vref_mv,
%        adc (channel or []), pwm (tk.pwm + slice, chan; [] if not PWMO), field
%   fit: @(kind) pins of the board that fit an interface of that kind
b = tk.boards(board);
inp = setdiff(b.gpio, b.out_only);
fit = @(kind) pins_for(tk.kinds(kind).pins, b, inp);
a = struct('name', {}, 'kind', {}, 'pin', {}, 'pull', {}, 'invert', {}, 'swap', {}, ...
    'vref_mv', {}, 'adc', {}, 'pwm', {}, 'field', {});
if ~isfield(p, 'assign') || ~isfield(p.assign, board), return; end
s = p.assign.(board);
ifaces = cellfun(@(i) i.name, p.interfaces, 'UniformOutput', false);
used = containers.Map('KeyType', 'double', 'ValueType', 'char');
for n = fieldnames(s)'
    f = sprintf('assign.%s.%s', board, n{1});
    i = find(strcmp(ifaces, n{1}), 1);
    if isempty(i), bad('%s: no interface "%s"', f, n{1}); end
    kd = tk.kinds(p.interfaces{i}.kind);
    if strcmp(b.target, 'esp8266')
        error('toolkit:notImplemented', '%s: ESP8266 target: not implemented yet, models and wrapper are ready.', f);
    end
    x = s.(n{1});
    if ~isstruct(x) || ~isscalar(x), bad('%s: must be an object', f); end
    u = setdiff(fieldnames(x), [{'pin'}; kd.aset(:, 1)]);
    if ~isempty(u), bad('%s.%s: unknown field (kind %s takes pin%s)', f, u{1}, kd.name, sprintf(', %s', kd.aset{:, 1})); end
    if ~isfield(x, 'pin'), bad('%s.pin: missing', f); end
    ok = fit(kd.name);
    if isempty(ok)
        bad('%s: no pin of board %s can provide kind %s (no DAC)', f, board, kd.name);
    end
    if kd.m > 1
        error('toolkit:notImplemented', '%s: pins for %s interfaces come with milestone M2.', f, kd.name);
    end
    pin = x.pin;
    if ~isnumeric(pin) || ~isscalar(pin) || ~any(pin == ok)
        bad('%s.pin: %s does not fit kind %s on board %s (allowed: %s)', f, pin_text(pin), kd.name, board, tk.pin_ranges(ok));
    end
    r = struct('name', n{1}, 'kind', kd.name, 'pin', pin, 'pull', 'none', 'invert', false, ...
        'swap', false, 'vref_mv', b.vref_mv, 'adc', [], 'pwm', [], 'field', f);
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
