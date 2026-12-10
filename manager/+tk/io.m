function io(sub, varargin)
%IO toolkit io add <name> <Kind> [Freq f] [Init v] [Safe v] [MaxFreq f] [Timeout s] [Edge e]
%   toolkit io remove <name> [Cascade true]
%   toolkit io list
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
    case 'list'
        tk.args(varargin, struct(), 0);
        list(p);
    otherwise
        error('toolkit:usage', 'io: add, remove or list.');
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
% interfaces, their settings, assignment on the active board, connections
% ponytail: free pins that fit each interface come with the pin rules (Phase 4)
if isempty(p.interfaces), fprintf('No interfaces (toolkit io add <name> <Kind>).\n'); return; end
a = struct();
if isfield(p.assign, p.board), a = p.assign.(p.board); end
fprintf('%-16s %-5s %-28s %-14s %s\n', 'interface', 'kind', 'settings', ['pin (' p.board ')'], 'connections');
for k = 1:numel(p.interfaces)
    i = p.interfaces{k};
    f = setdiff(fieldnames(i), {'name', 'kind'}, 'stable');
    st = strjoin(cellfun(@(x) sprintf('%s=%s', x, jsonencode(i.(x))), f, 'UniformOutput', false), ' ');
    pin = '-';
    if isfield(a, i.name), pin = sprintf('GP%d', a.(i.name).pin); end
    c = p.connections(cellfun(@(x) startsWith(x.producer, ['io.' i.name]) || ...
        startsWith(x.consumer, ['io.' i.name]), p.connections));
    cs = strjoin(cellfun(@(x) sprintf('%s->%s', x.producer, x.consumer), c, 'UniformOutput', false), ', ');
    if isempty(cs), cs = '-'; end
    fprintf('%-16s %-5s %-28s %-14s %s\n', i.name, i.kind, st, pin, cs);
end
end
