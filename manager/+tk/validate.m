function validate(p, newNames, ports)
%VALIDATE Edit-level checks of a project (struct as tk.json_read returns it), docs/manager_design.md
%   section 3 "Validation levels". Errors (toolkit:invalid) name the field.
%   newNames: names being created now (cellstr), or true when all are (toolkit new); a new name
%             must not exist on the MATLAB path.
%   ports:    module ports as tk.ports returns them (connections are checked against them).
if nargin < 2, newNames = {}; end
if nargin < 3, ports = struct(); end
isNew = @(n) (islogical(newNames) && newNames) || (iscell(newNames) && any(strcmp(n, newNames)));
fields(p, {'schema', 'name', 'board', 'toolkit', 'tasks', 'modules', 'interfaces', 'assign', ...
           'connections', 'watchdog_ms'}, {'schema', 'name', 'board', 'toolkit', 'tasks', 'watchdog_ms'}, '');
if ~isnumeric(p.schema) || ~isscalar(p.schema) || p.schema ~= round(p.schema) || p.schema < 1
    bad('schema: must be a positive integer');
end
if p.schema > 1
    error('toolkit:newerSchema', 'project.json has schema %d, this toolkit reads schema 1: update the toolkit.', p.schema);
end
for f = {'modules', 'interfaces', 'connections'}
    if ~isfield(p, f{1}), p.(f{1}) = {}; end
    if ~iscell(p.(f{1})), bad('%s: must be a list', f{1}); end
end
if ~isfield(p, 'assign'), p.assign = struct(); end
tk.check_name(p.name, 'name', isNew(p.name));
if ~ischar(p.board) || isempty(tk.boards(p.board))
    bad('board: unknown board "%s" (known: %s)', to_text(p.board), strjoin({tk.boards().name}, ', '));
end

fields(p.toolkit, {'url', 'ref', 'commit'}, {'url', 'ref', 'commit'}, 'toolkit.');
if ~ischar(p.toolkit.url) || isempty(p.toolkit.url), bad('toolkit.url: must be a git URL'); end
if ~ischar(p.toolkit.ref) || isempty(p.toolkit.ref), bad('toolkit.ref: must be a tag, branch or commit'); end
if ~ischar(p.toolkit.commit) || isempty(regexp(p.toolkit.commit, '^[0-9a-f]{40}$', 'once'))
    bad('toolkit.commit: must be a full 40-character commit SHA');
end

% tasks: unique names, whole ms in [1, 60000], sorted fastest first, harmonic (Q11)
if isempty(p.tasks) || ~iscell(p.tasks), bad('tasks: at least one task is needed'); end
names = {p.name};                                   % global names: project, tasks, modules, interfaces
ms = zeros(1, numel(p.tasks));
for k = 1:numel(p.tasks)
    f = sprintf('tasks{%d}', k);
    t = p.tasks{k};
    fields(t, {'name', 'period'}, {'name', 'period'}, [f '.']);
    names = global_name(t.name, [f '.name'], names, isNew);
    if ~isnumeric(t.period) || ~isscalar(t.period) || t.period * 1000 < 1 - 1e-9 || ...
            t.period > 60 || abs(t.period * 1000 - round(t.period * 1000)) > 1e-6
        bad('%s.period: must be a whole number of ms in [0.001, 60] s (1 kHz tick)', f);
    end
    ms(k) = round(t.period * 1000);
    if k > 1 && ms(k) <= ms(k-1)
        bad('%s.period: tasks must have unique periods, sorted fastest first', f);
    end
    if k > 1 && mod(ms(k), ms(k-1))
        bad('%s.period: %d ms is not a multiple of %d ms (periods must be harmonic)', f, ms(k), ms(k-1));
    end
end
tasks = cellfun(@(t) t.name, p.tasks, 'UniformOutput', false);

for k = 1:numel(p.modules)
    f = sprintf('modules{%d}', k);
    m = p.modules{k};
    fields(m, {'name', 'task'}, {'name', 'task'}, [f '.']);
    names = global_name(m.name, [f '.name'], names, isNew);
    if ~ischar(m.task) || ~any(strcmp(m.task, tasks))
        bad('%s.task: unknown task "%s" (tasks: %s)', f, to_text(m.task), strjoin(tasks, ', '));
    end
end

for k = 1:numel(p.interfaces)
    f = sprintf('interfaces{%d}', k);
    i = p.interfaces{k};
    if ~isstruct(i) || ~isscalar(i) || ~isfield(i, 'kind'), bad('%s.kind: missing', f); end
    kd = tk.kinds(i.kind);
    if ~ischar(i.kind) || isempty(kd)
        bad('%s.kind: unknown kind "%s" (known: %s)', f, to_text(i.kind), strjoin({tk.kinds().name}, ', '));
    end
    st = kd.set;
    req = st(cellfun(@isempty, st(:, 3)), 1)';
    fields(i, [{'name', 'kind'} st(:, 1)'], [{'name', 'kind'} req], [f '.']);
    names = global_name(i.name, [f '.name'], names, isNew);
    for r = 1:size(st, 1)
        key = st{r, 1};
        if ~isfield(i, key), continue; end
        v = i.(key);
        g = sprintf('%s.%s', f, key);
        if iscell(st{r, 2})
            if ~ischar(v) || ~any(strcmp(v, st{r, 2})), bad('%s: must be one of %s', g, strjoin(st{r, 2}, ' / ')); end
        elseif strcmp(st{r, 2}, 'logical')
            if ~islogical(v) || ~isscalar(v), bad('%s: must be true or false', g); end
        elseif ~isnumeric(v) || ~isscalar(v) || ~isfinite(v) || v < st{r, 4} || v > st{r, 5}
            bad('%s: must be a number in [%g, %g]', g, st{r, 4}, st{r, 5});
        end
    end
end
ifaces = cellfun(@(i) i.name, p.interfaces, 'UniformOutput', false);

% assignments: keyed by board, then interface; each board's set against its pin rules
if ~isstruct(p.assign) || ~isscalar(p.assign), bad('assign: must be an object'); end
for b = fieldnames(p.assign)'
    if isempty(tk.boards(b{1})), bad('assign.%s: unknown board', b{1}); end
    a = p.assign.(b{1});
    if ~isstruct(a) || ~isscalar(a), bad('assign.%s: must be an object', b{1}); end
    for n = fieldnames(a)'
        if ~any(strcmp(n{1}, ifaces)), bad('assign.%s.%s: no interface "%s"', b{1}, n{1}, n{1}); end
    end
    tk.assignments(p, b{1});
end

% connections: endpoints exist and point the right way, no io -> io, no duplicate pair, at most
% one producer per consumer, same type and dimensions on both ends
e = tk.endpoints(p, ports);
fed = {};
for k = 1:numel(p.connections)
    f = sprintf('connections{%d}', k);
    c = p.connections{k};
    fields(c, {'producer', 'consumer'}, {'producer', 'consumer'}, [f '.']);
    g = sprintf('%s (%s -> %s)', f, to_text(c.producer), to_text(c.consumer));   % names the connection
    a = endpoint(e, c.producer, 'producer', [g ' producer'], p);
    z = endpoint(e, c.consumer, 'consumer', [g ' consumer'], p);
    if isempty(a.owner) && isempty(z.owner)
        bad('%s: %s -> %s connects two interfaces; no task would run it (put a module in between)', f, a.name, z.name);
    end
    if any(strcmp(z.name, fed))
        bad('%s: %s already has a producer (one producer per consumer)', f, z.name);
    end
    fed{end+1} = z.name; %#ok<AGROW>
    if ~strcmp(a.type, z.type) || ~strcmp(a.dims, z.dims)
        bad('%s: %s (%s [%s]) does not match %s (%s [%s])', f, a.name, a.type, a.dims, z.name, z.type, z.dims);
    end
end

w = p.watchdog_ms;
if ~isnumeric(w) || ~isscalar(w) || w ~= round(w) || w <= ms(end) || w > 8388
    bad('watchdog_ms: must be a whole number of ms in (%d, 8388] (longer than the slowest task)', ms(end));
end
end

function names = global_name(n, field, names, isNew)
tk.check_name(n, field, isNew(n));
if any(strcmp(n, names)), bad('%s: "%s" is already used (project, task, module and interface names are global)', field, n); end
names{end+1} = n;
end

function x = endpoint(e, name, role, field, p)
if ~ischar(name), bad('%s: must be text', field); end
i = find(strcmp({e.name}, name), 1);
if isempty(i)
    parts = strsplit(name, '.');
    mods = cellfun(@(m) m.name, p.modules, 'UniformOutput', false);
    if numel(parts) ~= 2
        bad('%s: "%s" is not io.<interface> or <module>.<port>', field, name);
    elseif strcmp(parts{1}, 'io')
        bad('%s: no interface port "%s"', field, name);
    elseif ~any(strcmp(parts{1}, mods))
        bad('%s: no module "%s"', field, parts{1});
    else
        bad('%s: module %s has no port %s', field, parts{1}, parts{2});
    end
end
x = e(i);
if ~strcmp(x.role, role)
    what = struct('producer', 'an input (it consumes data)', 'consumer', 'an output (it produces data)');
    bad('%s: %s is %s, it cannot be a %s', field, name, what.(role), role);
end
end

function fields(s, allowed, required, prefix)
if ~isstruct(s) || ~isscalar(s), bad('%s: must be an object', strip_dot(prefix)); end
f = fieldnames(s);
u = setdiff(f, allowed);
if ~isempty(u), bad('%s%s: unknown field', prefix, u{1}); end
m = setdiff(required, f);
if ~isempty(m), bad('%s%s: missing', prefix, m{1}); end
end

function bad(varargin)
throwAsCaller(MException('toolkit:invalid', varargin{:}));
end

function t = strip_dot(prefix)
t = regexprep(prefix, '\.$', '');
if isempty(t), t = 'project'; end
end

function t = to_text(x)
if ischar(x), t = x; else, t = jsonencode(x); end
end
