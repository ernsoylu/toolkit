function steps = rates(root, p)
%RATES Compiled-rate checks (docs/manager_design.md section 4 "Module rate", "Wrapper"): every module must
%   compile to the single discrete rate of its task, else the top-level blocks at another rate
%   are named; then steps(k) = index i of the wrapper's step<i> function for task k (NaN for a
%   task without modules), from the wrapper's compiled rates (fastest first).
tasks = cellfun(@(t) t.name, p.tasks, 'UniformOutput', false);
per = cellfun(@(t) t.period, p.tasks);
for k = 1:numel(p.modules)
    m = p.modules{k};
    T = per(strcmp(tasks, m.task));
    [r, blk] = compiled(m.name);
    bad = blk(cellfun(@(x) any(abs(x - T) > 1e-9), r));
    if ~isempty(bad)
        error('toolkit:rate', ['module %s runs in task %s (Ts_%s = %g s) but compiles multi-rate: %s ' ...
            'use another rate (set TaskRate / SampleTime to Ts_%s).'], m.name, m.task, m.name, T, ...
            strjoin(strrep(bad, newline, ' '), ', '), m.name);
    end
end
steps = nan(1, numel(per));
if isempty(p.modules), return; end                  % empty wrapper: nothing to compile
w = [p.name '_wrapper'];
r = compiled(w, fullfile(root, 'wrapper', [w '.slx']));
r = unique(round([r{:}] * 1e9)) / 1e9;
extra = setdiff(r, round(per * 1e9) / 1e9);
if ~isempty(extra)
    error('toolkit:rate', '%s compiles a rate that is no task period: %s s', w, mat2str(extra));
end
for k = 1:numel(per)
    i = find(abs(r - per(k)) < 1e-9, 1);
    if ~isempty(i), steps(k) = i - 1; end
end
end

function [r, blk] = compiled(m, f)
% discrete periods (row vector per top-level block) of the compiled model M
loaded = bdIsLoaded(m);
if ~loaded && nargin > 1, load_system(f); elseif ~loaded, load_system(m); end
try
    feval(m, [], [], [], 'compile');
catch me
    if ~loaded, close_system(m, 0); end
    if strcmp(me.identifier, 'Simulink:Engine:NoBlocksInModel')
        error('toolkit:invalid', ['%s has no logic yet (only ports and virtual blocks): Simulink cannot ' ...
            'compile or generate code for it. Add its blocks, or remove the module.'], m);
    end
    rethrow(me);
end
c = onCleanup(@() done(m, loaded));             % one cleanup: term before close
blk = find_system(m, 'SearchDepth', 1, 'Type', 'block');
blk = blk(~strcmp(blk, m));
r = cell(size(blk));
for k = 1:numel(blk)
    ts = get_param(blk{k}, 'CompiledSampleTime');
    if ~iscell(ts), ts = {ts}; end
    ts = vertcat(ts{:});
    r{k} = ts(ts(:, 1) > 0 & isfinite(ts(:, 1)), 1)';
end
blk = regexprep(blk, ['^' m '/'], '');
end

function done(m, loaded)
feval(m, [], [], [], 'term');
if ~loaded, close_system(m, 0); end
end
