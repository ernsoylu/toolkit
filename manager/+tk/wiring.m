function w = wiring(p, ports)
%WIRING Wiring of the wrapper from project.json and the module ports (pure, no Simulink): edges
%   (cross-task ones get a Rate Transition), open module inputs / unused outputs, undriven output
%   interfaces, input interface owners, build-level warnings. Errors (toolkit:invalid): a cycle
%   of connections inside one task, a clash in the generated C symbols.
%   w.edges:    struct (src, dst, type, dims, rt): src / dst endpoint names
%   w.owner:    struct: input interface port -> owner task index (its fastest consumer)
%   w.open_in / w.unused_out / w.undriven / w.unowned: endpoint structs (tk.endpoints)
%   w.depth:    struct: module -> dataflow depth inside its task (0 = fed by no module of it)
%   w.warnings: cellstr (build level, docs/manager_design.md section 3)
%   w.unwired:  logical per warning: an open end (toolkit build AllowUnwired true accepts it)
tasks = cellfun(@(t) t.name, p.tasks, 'UniformOutput', false);
e = tk.endpoints(p, ports);
ti = @(x) find(strcmp(tasks, x.task));
mtask = struct();
for k = 1:numel(p.modules), mtask.(p.modules{k}.name) = find(strcmp(tasks, p.modules{k}.task)); end
ep = @(n) e(strcmp({e.name}, n));
w = struct('edges', {struct('src', {}, 'dst', {}, 'type', {}, 'dims', {}, 'rt', {})}, ...
    'owner', struct(), 'open_in', {[]}, 'unused_out', {[]}, 'undriven', {[]}, 'unowned', {[]}, ...
    'depth', struct(), 'warnings', {{}}, 'unwired', false(1, 0));

% input interfaces: owner = the tasks of their consumers (build level: exactly one)
inIf = e(strcmp({e.role}, 'producer') & cellfun(@isempty, {e.owner}));
for k = 1:numel(inIf)
    c = p.connections(cellfun(@(x) strcmp(x.producer, inIf(k).name), p.connections));
    t = unique(cellfun(@(x) ti(ep(x.consumer)), c));
    if isempty(t), continue; end
    w.owner.(inIf(k).name(4:end)) = t(1);
    if numel(t) > 1
        w.warnings{end+1} = sprintf('%s is consumed by tasks %s: an input is sampled by one task (connect the others through a module of task %s)', ...
            inIf(k).name, strjoin(tasks(t), ', '), tasks{t(1)});
    end
end
owner = @(x) w.owner.(x.name(4:end));

for k = 1:numel(p.connections)
    a = ep(p.connections{k}.producer);
    z = ep(p.connections{k}.consumer);
    rt = ~isempty(a.owner) && ~isempty(z.owner) && ~strcmp(a.task, z.task) || ...
         isempty(a.owner) && owner(a) ~= ti(z);      % root inport at its owner task's rate
    w.edges(end+1) = struct('src', a.name, 'dst', z.name, 'type', z.type, 'dims', z.dims, 'rt', rt);
end
src = {w.edges.src};
dst = {w.edges.dst};
isMod = ~cellfun(@isempty, {e.owner});
w.open_in = e(isMod & strcmp({e.role}, 'consumer') & ~ismember({e.name}, dst));
w.unused_out = e(isMod & strcmp({e.role}, 'producer') & ~ismember({e.name}, src));
w.undriven = e(~isMod & strcmp({e.role}, 'consumer') & ~ismember({e.name}, dst));
w.unowned = e(~isMod & strcmp({e.role}, 'producer') & ~ismember({e.name}, src));
w.unwired = false(size(w.warnings));
for x = w.open_in, w.warnings{end+1} = sprintf('%s is not connected (initial value)', x.name); end
for x = w.undriven, w.warnings{end+1} = sprintf('output interface %s has no producer (initial value)', x.name); end
for x = w.unowned, w.warnings{end+1} = sprintf('input interface %s is not read by any module', x.name); end
w.unwired(end+1:numel(w.warnings)) = true;
for k = 1:numel(tasks)
    if ~any(cellfun(@(m) strcmp(m.task, tasks{k}), p.modules))
        w.warnings{end+1} = sprintf('task %s has no module (its step function would not exist)', tasks{k});
        w.unwired(end+1) = false;
    end
end

% same-task module graph: cycles are errors, depth orders the layout
mods = cellfun(@(m) m.name, p.modules, 'UniformOutput', false);
n = numel(mods);
A = false(n);
for x = w.edges
    i = find(strcmp(mods, strtok(x.src, '.')));
    j = find(strcmp(mods, strtok(x.dst, '.')));
    if ~isempty(i) && ~isempty(j) && mtask.(mods{i}) == mtask.(mods{j}), A(i, j) = true; end
end
cyc = find_cycle(A);
if ~isempty(cyc)
    error('toolkit:invalid', ['connections: a cycle inside task %s: %s (feedback goes inside one module, ' ...
        'or across tasks)'], p.modules{cyc(1)}.task, strjoin(mods([cyc cyc(1)]), ' -> '));
end
d = zeros(1, n);
for it = 1:n                                        % longest path from a source, n passes suffice
    for j = 1:n
        if any(A(:, j)), d(j) = max(d(A(:, j))) + 1; end
    end
end
for k = 1:n, w.depth.(mods{k}) = d(k); end

symbols(p);
end

function c = find_cycle(A)
% one cycle of the directed graph A (node indices) or []
n = size(A, 1);
state = zeros(1, n);                                % 0 new, 1 on stack, 2 done
stack = [];
c = [];
for s = 1:n
    if state(s) == 0, visit(s); end
    if ~isempty(c), return; end
end
    function visit(u)
        state(u) = 1;
        stack(end+1) = u;
        for v = find(A(u, :))
            if ~isempty(c), return; end
            if state(v) == 1
                c = stack(find(stack == v, 1):end);
                return
            elseif state(v) == 0
                visit(v);
            end
        end
        stack(end) = [];
        state(u) = 2;
    end
end

function symbols(p)
% the C symbols generate will emit (docs/manager_design.md section 3 "Generated C symbols"): unique, and
% no clash with C / Pico SDK / FreeRTOS names
w = [p.name '_wrapper'];
s = cell(0, 2);
for k = 1:numel(p.interfaces)
    i = p.interfaces{k};
    kd = tk.kinds(i.kind);
    for r = 1:size(kd.ports, 1)
        s(end+1, :) = {[i.name kd.ports{r, 1}], sprintf('interface %s (%s)', i.name, i.kind)}; %#ok<AGROW>
    end
end
s(end+1, :) = {w, 'wrapper model'};
s(end+1, :) = {[w '_initialize'], 'wrapper'};
for k = 1:numel(p.tasks)
    t = p.tasks{k}.name;
    s(end+1, :) = {sprintf('%s_step%d', w, k-1), sprintf('task %s', t)}; %#ok<AGROW>
    s(end+1, :) = {['io_read_' t], sprintf('task %s', t)}; %#ok<AGROW>
    s(end+1, :) = {['io_write_' t], sprintf('task %s', t)}; %#ok<AGROW>
end
for k = 1:numel(p.modules), s(end+1, :) = {p.modules{k}.name, 'module'}; end %#ok<AGROW>
[u, ~, j] = unique(s(:, 1));
for k = find(accumarray(j, 1) > 1)'
    error('toolkit:invalid', 'generated C symbol %s is emitted twice (%s)', u{k}, strjoin(s(j == k, 2), ' and '));
end
% ponytail: exact names + FreeRTOS prefixes; a full Pico SDK symbol list waits for a real clash
reserved = {'main', 'printf', 'malloc', 'free', 'exit', 'abort', 'stdin', 'stdout', 'stderr', ...
            'i2c0', 'i2c1', 'spi0', 'spi1', 'uart0', 'uart1', 'pio0', 'pio1', 'adc', 'pwm', 'gpio', ...
            'io_init', 'io_adc_read'};
for k = 1:size(s, 1)
    if any(strcmp(s{k, 1}, reserved)) || ~isempty(regexp(s{k, 1}, '^(v|x|pv|ux|ul|pc|config|port|tsk|pd)[A-Z]', 'once'))
        error('toolkit:invalid', 'generated C symbol %s (%s) clashes with a C library / Pico SDK / FreeRTOS name', s{k, 1}, s{k, 2});
    end
end
end
