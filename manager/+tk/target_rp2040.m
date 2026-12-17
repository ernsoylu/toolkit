function target_rp2040(root, p, w, hdr)
%TARGET_RP2040 Write target/rp2040/ from project.json and the wiring (tk.wiring): CMakeLists.txt,
%   FreeRTOSConfig.h, main.c, io_map.c / io_map.h, io_math.h, README.md (docs/manager_design.md Phases 4, 5).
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
ctr = {}; pwmi = {}; pr = {};
for x = a
    i = p.interfaces{cellfun(@(q) strcmp(q.name, x.name), p.interfaces)};
    P = x.pin;
    pins = sprintf('GP%d', P);
    if strcmp(x.kind, 'ENC'), pins = sprintf('GP%d (A) GP%d (B)', P, P + 1); end
    summary{end+1} = sprintf(' *   %-16s %-5s %s', x.name, x.kind, pins); %#ok<AGROW>
    if any(strcmp(x.kind, {'DI', 'PWMI', 'CNT', 'ENC'}))
        for q = P:P + strcmp(x.kind, 'ENC')
            init{end+1} = sprintf('    gpio_init(%d); gpio_set_dir(%d, GPIO_IN); gpio_set_pulls(%d, %s, %s);', ...
                q, q, q, cbool(strcmp(x.pull, 'up')), cbool(strcmp(x.pull, 'down'))); %#ok<AGROW>
        end
    end
    pr{end+1} = print_item(x.kind, x.name, numel(ctr)); %#ok<AGROW>
    switch x.kind
        case 'DI'
            rd = add(rd, owner(w, x.name), sprintf('    %s = %sgpio_get(%d);', x.name, neg(x.invert), P));
        case {'CNT', 'ENC'}
            j = numel(ctr);
            ctr{end+1} = sprintf('    { pio%d, %d, %d, %s, 0 },   /* %s */', x.pio(1), x.pio(2), P, ...
                cbool(strcmp(x.kind, 'ENC')), x.name); %#ok<AGROW>
            if strcmp(x.kind, 'ENC')
                rd = add(rd, owner(w, x.name), sprintf('    %s = io_enc_read(&io_ctr[%d], %s);', x.name, j, cbool(x.swap)));
            else
                mode = 0;                                   % both edges; else 1: low -> high, 2: high -> low
                if ~strcmp(i.edge, 'both'), mode = 2 - xor(strcmp(i.edge, 'rising'), x.invert); end
                rd = add(rd, owner(w, x.name), sprintf('    %s = io_cnt_read(&io_ctr[%d], %du);   /* %s edges%s */', ...
                    x.name, j, mode, i.edge, inverted(x.invert)));
            end
        case 'PWMI'
            j = numel(pwmi);
            pwmi{end+1} = sprintf('    { "%s", %d, %s, 0, 0, { .timeout_us = %du, .limit = %du } },', x.name, P, ...
                cbool(x.invert), round(i.timeout * 1e6), ceil(2 * i.max_freq / 1000) + 2); %#ok<AGROW>
            port = {x.name, [x.name '_freq'], [x.name '_ok']};
            own = cellfun(@(q) owner(w, q), port, 'UniformOutput', false);
            for k = unique([own{:}])
                mine = cellfun(@(o) isequal(o, k), own);
                asg = '';
                if mine(1), asg = [asg sprintf(' %s = d;', port{1})]; end %#ok<AGROW>
                if mine(2), asg = [asg sprintf(' %s = f;', port{2})]; end %#ok<AGROW>
                call = sprintf('io_pwmi_read(&io_pwmi[%d], &d, &f);', j);
                if mine(3), call = sprintf('%s = %s', port{3}, call); else, call = ['(void)' call]; end
                rd = add(rd, k, sprintf('    { uint16_t d; uint32_t f; %s%s }', call, asg));
            end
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
% CNT / ENC: load each block's programs (ENC at offset 0), then start the state machines
c = a(ismember({a.kind}, {'CNT', 'ENC'}));
for blk = 0:1
    in = arrayfun(@(y) y.pio(1), c) == blk;
    for kd = {'ENC', 'CNT'}
        on = find(in & strcmp({c.kind}, kd{1}));
        if isempty(on), continue; end
        st = arrayfun(@(q) sprintf(' io_ctr_start(&io_ctr[%d], off);', q - 1), on, 'UniformOutput', false);   % c = io_ctr order
        init{end+1} = sprintf('    { uint off = pio_add_program(pio%d, &io_%s_program);%s }', blk, lower(kd{1}), [st{:}]); %#ok<AGROW>
    end
end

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
boot2 = '# boot stage 2: the SDK board''s own';
if ~isempty(b.boot2), boot2 = sprintf('set(PICO_DEFAULT_BOOT_STAGE2 %s)   # flash unknown: generic, slow reads', b.boot2); end
if ~isempty(b.flash_bytes)                          % no SDK board header: the linker and the code need it
    boot2 = sprintf('%s\nset(PICO_FLASH_SIZE_BYTES %d)\nadd_compile_definitions(PICO_FLASH_SIZE_BYTES=%d)', ...
        boot2, b.flash_bytes, b.flash_bytes);
end
v = struct('header', hdr, 'name', p.name, 'board', p.board, 'wrapper', wr, 'pico_board', b.pico_board, 'boot2', boot2, ...
    'clk', sprintf('%d', b.clk_sys_hz), 'watchdog_ms', sprintf('%d', p.watchdog_ms), ...
    'max_prio', sprintf('%d', n + 3), 'monitor_prio', sprintf('%d', n + 2), 'status', status, ...
    'tasks', strjoin(rows, newline), 'decls', strjoin(decls, newline), 'init', strjoin(init, newline), ...
    'safe', strjoin(safe, newline), 'summary', strjoin(summary, newline), ...
    'outputs', strjoin(outs, newline));
v.tasks_c = strjoin(fns, newline);
v.defs = sprintf('#define IO_N_CTR %d\n#define IO_N_PWMI %d', numel(ctr), numel(pwmi));
v.ctr_table = strjoin(ctr, newline);
v.pwmi_table = strjoin(pwmi, newline);
v.print = strjoin(pr, newline);
tk.template('rp2040/CMakeLists.txt', fullfile(d, 'CMakeLists.txt'), v);
tk.template('rp2040/FreeRTOSConfig.h', fullfile(d, 'FreeRTOSConfig.h'), v);
tk.template('rp2040/main.c', fullfile(d, 'main.c'), v);
tk.template('rp2040/io_map.h', fullfile(d, 'io_map.h'), v);
tk.template('rp2040/io_math.h', fullfile(d, 'io_math.h'), v);
tk.template('rp2040/io_map.c', fullfile(d, 'io_map.c'), setfield(v, 'tasks', v.tasks_c)); %#ok<SFLD>
tk.template('rp2040/README.md', fullfile(d, 'README.md'), v);

end

function t = print_item(kind, n, j)
% printf of io_print ('i'): name=value per port; CNT / ENC also .total / .reads (j: io_ctr index)
switch kind
    case {'DI', 'DO'}
        t = sprintf('    printf(" %s=%%d", (int)(%s != 0));', n, n);
    case {'AIN', 'PWMO'}
        t = sprintf('    printf(" %s=%%lu", (unsigned long)%s);', n, n);
    case 'CNT'
        t = sprintf(['    printf(" %s=%%lu %s.total=%%lu %s.reads=%%lu", (unsigned long)%s, ' ...
            '(unsigned long)io_ctr[%d].total, (unsigned long)io_ctr[%d].reads);'], n, n, n, n, j, j);
    case 'ENC'
        t = sprintf(['    printf(" %s=%%ld %s.total=%%ld %s.reads=%%lu", (long)%s, ' ...
            '(long)(int32_t)io_ctr[%d].total, (unsigned long)io_ctr[%d].reads);'], n, n, n, n, j, j);
    case 'PWMI'
        t = sprintf('    printf(" %s=%%lu %s_freq=%%lu %s_ok=%%d", (unsigned long)%s, (unsigned long)%s_freq, (int)(%s_ok != 0));', ...
            n, n, n, n, n, n);
    otherwise
        t = '';
end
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
