function io(sub, varargin)
%IO toolkit io add <name> <Kind> [Freq f] [Init v] [Safe v] [MaxFreq f] [Timeout s] [Edge e]
%   toolkit io remove <name> [Cascade true]
%   toolkit io list
%   toolkit io assign <name> GP<n> [Pull ..] [Invert ..] [Vref ..] [Board ..]  |  io unassign <name>
%   toolkit io assign <name> onboard:<resource> [..]   (an on-board part of the board, io list)
%   Interfaces are what the application needs (board-independent root ports of the wrapper);
%   kinds and their settings: tk.kinds. remove also drops the interface's pin assignments.
[proj, root, p] = tk.ctx();
switch lower(char(sub))
    case 'add'
        opt = {'Freq', 'freq'; 'Init', 'init'; 'Safe', 'safe'; 'MaxFreq', 'max_freq'; ...
               'Timeout', 'timeout'; 'Edge', 'edge'};
        [pos, o] = tk.args(varargin, cell2struct(repmat({''}, size(opt, 1), 1), opt(:, 1), 1), 2);
        kd = tk.kinds(upper(pos{2}));
        if isempty(kd)
            error('toolkit:invalid', 'io: unknown kind "%s" (known: %s).', pos{2}, strjoin({tk.kinds().name}, ', '));
        end
        s = struct('name', pos{1}, 'kind', kd.name);
        for r = 1:size(opt, 1)
            v = o.(opt{r, 1});
            if isempty(v), continue; end
            j = find(strcmp(kd.set(:, 1), opt{r, 2}));
            if isempty(j)
                error('toolkit:invalid', 'io %s: a %s has no setting %s.', pos{1}, kd.name, opt{r, 1});
            end
            s.(opt{r, 2}) = convert(v, kd.set{j, 2}, opt{r, 1});
        end
        for j = 1:size(kd.set, 1)                    % defaults of the settings not given
            if ~isfield(s, kd.set{j, 1}) && ~isempty(kd.set{j, 3}), s.(kd.set{j, 1}) = kd.set{j, 3}; end
        end
        p.interfaces{end+1} = s;
        tk.save(proj, root, p, {s.name});
        fprintf('toolkit io add: %s (%s)\n', s.name, kd.name);
    case 'remove'
        [pos, o] = tk.args(varargin, struct('Cascade', false), 1);
        n = pos{1};
        i = find(cellfun(@(x) strcmp(x.name, n), p.interfaces), 1);
        if isempty(i), error('toolkit:invalid', 'io: no interface "%s".', n); end
        kd = tk.kinds(p.interfaces{i}.kind);
        own = strcat('io.', n, kd.ports(:, 1)');
        p.connections = tk.drop_connections(p.connections, @(e) any(strcmp(e, own)), ...
            sprintf('interface %s', n), o.Cascade);
        for b = fieldnames(p.assign)'
            if isfield(p.assign.(b{1}), n), p.assign.(b{1}) = rmfield(p.assign.(b{1}), n); end
        end
        p.interfaces(i) = [];
        tk.save(proj, root, p, {});
        fprintf('toolkit io remove: %s\n', n);
    case 'assign'
        [pos, o] = tk.args(varargin, struct('Pull', '', 'Invert', '', 'Vref', '', 'Swap', '', 'Board', p.board), 2);
        n = pos{1};
        i = find(cellfun(@(x) strcmp(x.name, n), p.interfaces), 1);
        if isempty(i), error('toolkit:invalid', 'io: no interface "%s".', n); end
        b = tk.boards(o.Board);
        if isempty(b), error('toolkit:invalid', 'io assign: unknown board "%s".', o.Board); end
        if ~strcmp(b.target, 'rp2040')
            error('toolkit:notImplemented', 'io assign: %s target: not implemented yet, models and wrapper are ready.', upper(b.target));
        end
        pin = regexp(pos{2}, '^(?:GP)?(\d+)$', 'tokens', 'once', 'ignorecase');
        ob = regexp(pos{2}, '^onboard:(\w+)$', 'tokens', 'once', 'ignorecase');
        if ~isempty(ob)
            s = struct('onboard', ob{1});
        elseif ~isempty(pin)
            s = struct('pin', str2double(pin{1}));
        else
            error('toolkit:usage', 'io assign: pin "%s" is not GP<n>, <n> or onboard:<resource>.', pos{2});
        end
        kd = tk.kinds(p.interfaces{i}.kind);
        opt = {'Pull', 'pull'; 'Invert', 'invert'; 'Vref', 'vref_mv'; 'Swap', 'swap'};
        for r = 1:size(opt, 1)
            v = o.(opt{r, 1});
            if isempty(v), continue; end
            j = find(strcmp(kd.aset(:, 1), opt{r, 2}));
            if isempty(j)
                error('toolkit:invalid', 'io assign %s: a %s has no setting %s.', n, kd.name, opt{r, 1});
            end
            s.(opt{r, 2}) = convert(v, kd.aset{j, 2}, opt{r, 1});
        end
        if ~isfield(p.assign, o.Board), p.assign.(o.Board) = struct(); end
        p.assign.(o.Board).(n) = s;
        tk.save(proj, root, p, {});
        fprintf('toolkit io assign: %s -> %s (%s)\n', n, pos{2}, o.Board);
    case 'unassign'
        [pos, o] = tk.args(varargin, struct('Board', p.board), 1);
        n = pos{1};
        if ~isfield(p.assign, o.Board) || ~isfield(p.assign.(o.Board), n)
            error('toolkit:invalid', 'io unassign: %s has no pin on board %s.', n, o.Board);
        end
        p.assign.(o.Board) = rmfield(p.assign.(o.Board), n);
        tk.save(proj, root, p, {});
        fprintf('toolkit io unassign: %s (%s)\n', n, o.Board);
    case 'list'
        tk.args(varargin, struct(), 0);
        list(p);
    otherwise
        error('toolkit:usage', 'io: add, remove, assign, unassign or list.');
end
end

function v = convert(v, cls, key)
if iscell(cls)
    v = lower(char(v));
elseif strcmp(cls, 'logical')
    if ischar(v)
        t = find(strcmpi(v, {'true', '1', 'false', '0'}));
        if isempty(t), error('toolkit:usage', '%s: "%s" is not true / false.', key, v); end
        v = t <= 2;
    else
        v = logical(v);
    end
elseif ischar(v)
    n = str2double(v);
    if isnan(n), error('toolkit:usage', '%s: "%s" is not a number.', key, v); end
    v = n;
else
    v = double(v);
end
end

function list(p)
% interfaces, their settings, assignment on the active board (or the free pins that fit),
% connections
if isempty(p.interfaces), fprintf('No interfaces (toolkit io add <name> <Kind>).\n'); return; end
b = tk.boards(p.board);
fit = @(k) [];
a = struct('name', {}, 'pin', {}, 'onboard', {}, 'kind', {});
if strcmp(b.target, 'rp2040'), [a, fit] = tk.assignments(p, p.board); end
used = [a.pin, [a(strcmp({a.kind}, 'ENC')).pin] + 1];
fprintf('%-16s %-5s %-28s %-24s %s\n', 'interface', 'kind', 'settings', ['pin (' p.board ')'], 'connections');
for k = 1:numel(p.interfaces)
    i = p.interfaces{k};
    f = setdiff(fieldnames(i), {'name', 'kind'}, 'stable');
    st = strjoin(cellfun(@(x) sprintf('%s=%s', x, jsonencode(i.(x))), f, 'UniformOutput', false), ' ');
    j = find(strcmp({a.name}, i.name), 1);
    if ~isempty(j) && ~isempty(a(j).onboard)
        pin = sprintf('onboard:%s (GP%d)', a(j).onboard, a(j).pin);
    elseif ~isempty(j)
        pin = sprintf('GP%d', a(j).pin);
    else
        pin = ['free: ' tk.pin_ranges(setdiff(fit(i.kind), used))];
    end
    c = p.connections(cellfun(@(x) startsWith(x.producer, ['io.' i.name]) || ...
        startsWith(x.consumer, ['io.' i.name]), p.connections));
    cs = strjoin(cellfun(@(x) sprintf('%s->%s', x.producer, x.consumer), c, 'UniformOutput', false), ', ');
    if isempty(cs), cs = '-'; end
    fprintf('%-16s %-5s %-28s %-24s %s\n', i.name, i.kind, st, pin, cs);
end
for r = b.resources
    k = strjoin(r.kinds, ' / ');
    if isempty(k), k = 'no interface'; end
    fprintf('(%s: on-board %s on %s, %s; %s: io assign <name> onboard:%s)\n', b.name, r.name, ...
        tk.pin_ranges(r.pins), r.note, k, r.name);
end
if ~isempty(b.pads), fprintf('(%s: %s are solder pads on the back)\n', b.name, tk.pin_ranges(b.pads)); end
end
