function validate(p, isNew)
%VALIDATE Edit-level checks of a project (struct as tk.json_read returns it), next_steps.md
%   section 3 "Validation levels". Errors (toolkit:invalid) name the field. isNew: the names are
%   being created (toolkit new), so they must not exist on the MATLAB path.
if nargin < 2, isNew = false; end
fields(p, {'schema', 'name', 'board', 'toolkit', 'tasks', 'modules', 'interfaces', 'assign', ...
           'connections', 'watchdog_ms'}, {'schema', 'name', 'board', 'toolkit', 'tasks', 'watchdog_ms'}, '');
if ~isnumeric(p.schema) || ~isscalar(p.schema) || p.schema ~= round(p.schema) || p.schema < 1
    bad('schema: must be a positive integer');
end
if p.schema > 1
    error('toolkit:newerSchema', 'project.json has schema %d, this toolkit reads schema 1: update the toolkit.', p.schema);
end
tk.check_name(p.name, 'name', isNew);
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
if ~iscell(p.tasks) || isempty(p.tasks), bad('tasks: at least one task is needed'); end
names = {p.name};
ms = zeros(1, numel(p.tasks));
for k = 1:numel(p.tasks)
    f = sprintf('tasks{%d}', k);
    t = p.tasks{k};
    fields(t, {'name', 'period'}, {'name', 'period'}, [f '.']);
    tk.check_name(t.name, [f '.name'], isNew);
    if any(strcmp(t.name, names)), bad('%s.name: "%s" is already used', f, t.name); end
    names{end+1} = t.name; %#ok<AGROW>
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

% ponytail: element checks of modules / interfaces / assign / connections land with Phase 2
for f = {'modules', 'interfaces', 'connections'}
    if isfield(p, f{1}) && ~iscell(p.(f{1})), bad('%s: must be a list', f{1}); end
end
if isfield(p, 'assign') && ~(isstruct(p.assign) && isscalar(p.assign)), bad('assign: must be an object'); end

w = p.watchdog_ms;
if ~isnumeric(w) || ~isscalar(w) || w ~= round(w) || w <= ms(end) || w > 8388
    bad('watchdog_ms: must be a whole number of ms in (%d, 8388] (longer than the slowest task)', ms(end));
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
