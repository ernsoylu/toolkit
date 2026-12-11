function target_rp2040(root, p, w, hdr)
%TARGET_RP2040 Write target/rp2040/ from project.json and the wiring (tk.wiring): CMakeLists.txt,
%   FreeRTOSConfig.h, main.c, io_map.c / io_map.h, io_math.h, README.md (next_steps.md Phase 4).
%   Only assigned interfaces of the active board get pin code (build refuses unassigned ones).
%   Task k (fastest first) calls <name>_wrapper_step<k-1> (<name>_wrapper_step with one task).
d = fullfile(root, 'target', 'rp2040');
if ~isfolder(d), mkdir(d); end
b = tk.boards(p.board);
wr = [p.name '_wrapper'];
tasks = cellfun(@(t) t.name, p.tasks, 'UniformOutput', false);
n = numel(tasks);
a = tk.assignments(p, p.board);

% which task reads / writes each interface: inputs by their owner, outputs by the task of their
% producer (undriven: task 1, where the wrapper's initial-value Constant runs)
rd = cell(1, n); wt = cell(1, n);
init = {}; safe = {}; summary = {}; outs = {};
if any(strcmp({a.kind}, 'AIN')), init{end+1} = '    adc_init();'; end
slices = [];
for x = a
    i = p.interfaces{cellfun(@(q) strcmp(q.name, x.name), p.interfaces)};
    P = x.pin;
    summary{end+1} = sprintf(' *   %-16s %-5s GP%d', x.name, x.kind, P); %#ok<AGROW>
    switch x.kind
        case 'DI'
            pu = strcmp(x.pull, 'up'); pd = strcmp(x.pull, 'down');
            init{end+1} = sprintf('    gpio_init(%d); gpio_set_dir(%d, GPIO_IN); gpio_set_pulls(%d, %s, %s);', ...
                P, P, P, cbool(pu), cbool(pd)); %#ok<AGROW>
            rd = add(rd, owner(w, x.name), sprintf('    %s = %sgpio_get(%d);', x.name, neg(x.invert), P));
        case 'AIN'
            init{end+1} = sprintf('    adc_gpio_init(%d);', P); %#ok<AGROW>
            rd = add(rd, owner(w, x.name), sprintf('    %s = io_ain_mv10(io_adc_read(%d), %du, %du);', ...
                x.name, x.adc, x.vref_mv, b.adc_full));
        case 'DO'
            lvl = @(v) double(xor(v, x.invert));
            init{end+1} = sprintf('    gpio_init(%d); gpio_put(%d, %d); gpio_set_dir(%d, GPIO_OUT);', ...
                P, P, lvl(i.init), P); %#ok<AGROW>
            safe{end+1} = sprintf('    gpio_put(%d, %d);', P, lvl(i.safe)); %#ok<AGROW>
            wt = add(wt, producer(p, tasks, x.name), sprintf('    gpio_put(%d, %s %s 0);', P, x.name, cmp(x.invert)));
            outs{end+1} = sprintf('| %s | DO | GP%d | %s | %s |', x.name, P, onoff(i.init, x.invert), onoff(i.safe, x.invert)); %#ok<AGROW>
        case 'PWMO'
            c = x.pwm;
            if ~any(slices == c.slice)
                slices(end+1) = c.slice; %#ok<AGROW>
                pw = a(strcmp({a.kind}, 'PWMO'));
                on = arrayfun(@(y) y.pwm.slice, pw) == c.slice;
                ch = arrayfun(@(y) y.pwm.chan, pw);
                pol = [any([pw(on & ch == 0).invert]), any([pw(on & ch == 1).invert])];
                init{end+1} = sprintf(['    { pwm_config c = pwm_get_default_config(); ' ...
                    'pwm_config_set_clkdiv_int_frac(&c, %d, %d); pwm_config_set_wrap(&c, %d); ' ...
                    'pwm_init(%d, &c, false); pwm_set_output_polarity(%d, %s, %s); }   /* %g Hz */'], ...
                    floor(c.div16 / 16), mod(c.div16, 16), c.top - 1, c.slice, c.slice, ...
                    cbool(pol(1)), cbool(pol(2)), c.achieved); %#ok<AGROW>
            end
            init{end+1} = sprintf('    pwm_set_chan_level(%d, %d, 0); gpio_set_function(%d, GPIO_FUNC_PWM);', ...
                c.slice, c.chan, P); %#ok<AGROW>
            safe{end+1} = sprintf('    pwm_set_chan_level(%d, %d, io_pwm_level(%du, %du));', ...
                c.slice, c.chan, round(i.safe * 100), c.top); %#ok<AGROW>
            wt = add(wt, producer(p, tasks, x.name), sprintf('    pwm_set_chan_level(%d, %d, io_pwm_level(%s, %du));', ...
                c.slice, c.chan, x.name, c.top));
            outs{end+1} = sprintf('| %s | PWMO %g Hz%s | GP%d | 0 %% | %g %% |', x.name, i.freq, ...
                inverted(x.invert), P, i.safe); %#ok<AGROW>
    end
end
for s = slices, init{end+1} = sprintf('    pwm_set_enabled(%d, true);', s); end %#ok<AGROW>

decls = {};
fns = {};
rows = {};
for k = 1:n
    t = tasks{k};
    decls{end+1} = sprintf('void io_read_%s(void);\nvoid io_write_%s(void);', t, t); %#ok<AGROW>
    fns{end+1} = sprintf('\nvoid io_read_%s(void)\n{\n%s}\n\nvoid io_write_%s(void)\n{\n%s}', ...
        t, body(rd{k}), t, body(wt{k})); %#ok<AGROW>
    step = sprintf('%s_step%d', wr, k - 1);
    if n == 1, step = [wr '_step']; end
    rows{end+1} = sprintf('    { "%s", %du, %d, io_read_%s, %s, io_write_%s },', t, ...
        round(p.tasks{k}.period * 1000), n - k + 2, t, step, t); %#ok<AGROW>
end

status = '/* no status light on this board */';
if ~isempty(b.ws2812), status = sprintf('#define STATUS_WS2812 %d   /* on-board RGB LED */', b.ws2812); end
v = struct('header', hdr, 'name', p.name, 'board', p.board, 'wrapper', wr, 'pico_board', b.pico_board, ...
    'clk', sprintf('%d', b.clk_sys_hz), 'watchdog_ms', sprintf('%d', p.watchdog_ms), ...
    'max_prio', sprintf('%d', n + 3), 'monitor_prio', sprintf('%d', n + 2), 'status', status, ...
    'tasks', strjoin(rows, newline), 'decls', strjoin(decls, newline), 'init', strjoin(init, newline), ...
    'safe', strjoin(safe, newline), 'summary', strjoin(summary, newline), ...
    'outputs', strjoin(outs, newline));
v.tasks_c = strjoin(fns, newline);
tk.template('rp2040/CMakeLists.txt', fullfile(d, 'CMakeLists.txt'), v);
tk.template('rp2040/FreeRTOSConfig.h', fullfile(d, 'FreeRTOSConfig.h'), v);
tk.template('rp2040/main.c', fullfile(d, 'main.c'), v);
tk.template('rp2040/io_map.h', fullfile(d, 'io_map.h'), v);
tk.template('rp2040/io_math.h', fullfile(d, 'io_math.h'), v);
tk.template('rp2040/io_map.c', fullfile(d, 'io_map.c'), setfield(v, 'tasks', v.tasks_c)); %#ok<SFLD>
tk.template('rp2040/README.md', fullfile(d, 'README.md'), v);

end

function c = add(c, k, s)
if isempty(k), return; end                   % an input nobody reads: not sampled at all
c{k}{end+1} = s;
end

function t = body(c)
if isempty(c), t = ''; else, t = sprintf('%s\n', c{:}); end
end

function t = cbool(v)
if v, t = 'true'; else, t = 'false'; end
end

function t = neg(inv)
if inv, t = '!'; else, t = ''; end
end

function t = cmp(inv)
if inv, t = '=='; else, t = '!='; end
end

function t = onoff(v, inv)
t = sprintf('%s (pin %s)', cbool(v), cbool(xor(v, inv)));
t = strrep(strrep(t, 'pin true', 'pin high'), 'pin false', 'pin low');
end

function t = inverted(inv)
if inv, t = ', inverted'; else, t = ''; end
end

function k = owner(w, name)
% task that samples an input interface ([] = nobody reads it)
k = [];
if isfield(w.owner, name), k = w.owner.(name); end
end

function k = producer(p, tasks, name)
% task that writes an output interface: its producer's, task 1 when undriven
c = p.connections(cellfun(@(q) strcmp(q.consumer, ['io.' name]), p.connections));
k = 1;
if isempty(c), return; end
m = p.modules{cellfun(@(q) strcmp(q.name, strtok(c{1}.producer, '.')), p.modules)};
k = find(strcmp(tasks, m.task));
end
