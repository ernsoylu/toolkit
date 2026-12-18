function tests = toolkit_manager_test
%TOOLKIT_MANAGER_TEST Project manager (manager/, docs/manager_design.md): runtests('tests/toolkit_manager_test.m')
%   - pure logic in this process, no Simulink: JSON round trip, validation, names, argument
%     parser, shell quoting, transaction rollback
%   - toolkit new: rejections (all before the first write) in this process; the full scenario in
%     separate `matlab -batch` processes on a fixture repo (a temporary git repo made from the
%     working tree, tag v0.0.0), so the open toolkit project is never touched
tests = functiontests(localfunctions);
end

function teardownOnce(~)
manager_fixture('clear');
end

% ------------------------------------------------------------------ JSON
function testJsonRoundTrip(tc)
a = struct('name', 'fast', 'period', 0.01);
b = struct('name', 'slow', 'period', 0.1);
c = struct('producer', 'io.x', 'consumer', 'm.x');
f = [tempname '.json'];
cleanup = onCleanup(@() delete(f));
for lst = {{}, {a}, {a, b}, {a, c}}                % 0, 1, 2 same-key, 2 mixed-key elements
    p = struct('schema', 1, 'tasks', lst(1), 'assign', struct());
    tk.json_write(f, p);
    q = tk.json_read(f);
    tc.verifyEqual(q, p, sprintf('%d element(s)', numel(lst{1})));
    tc.verifyTrue(startsWith(strtrim(regexp(fileread(f), '"tasks": *(\S)', 'tokens', 'once')), '['), ...
        'a list is always written as a JSON array');
end
end

% ------------------------------------------------------------------ validation
function testValidateGood(tc)
p = good_project();
tk.validate(p);
p.tasks{end+1} = struct('name', 'slow', 'period', 0.1);
tk.validate(p);
tc.verifyTrue(true);
end

function testValidateRejects(tc)
cases = {
    'tasks',       @(p) setfield(p, 'tasks', {}),                                  'at least one'
    'harmonic',    @(p) add_task(p, 'slow', 0.025),                                'harmonic'
    'sorted',      @(p) add_task(p, 'slow', 0.005),                                'sorted fastest first'
    'whole ms',    @(p) add_task(p, 'slow', 0.0205),                               'whole number of ms'
    'too long',    @(p) add_task(p, 'slow', 70),                                   'whole number of ms'
    'dup task',    @(p) add_task(p, 'fast', 0.1),                                  'already used'
    'task=name',   @(p) add_task(p, 'heater', 0.1),                                'already used'
    'unknown key', @(p) setfield(p, 'colour', 'red'),                              'colour: unknown field'
    'task key',    @(p) setfield(p, 'tasks', {struct('name','fast','period',0.01,'prio',1)}), 'tasks{1}.prio: unknown field'
    'missing',     @(p) rmfield(p, 'board'),                                       'board: missing'
    'board',       @(p) setfield(p, 'board', 'uno'),                               'unknown board "uno"'
    'C keyword',   @(p) setfield(p, 'name', 'static'),                             'C keyword'
    'MAB name',    @(p) setfield(p, 'name', 'Reset'),                              'MAB'
    'io',          @(p) setfield(p, 'name', 'io'),                                 'reserved'
    'identifier',  @(p) setfield(p, 'name', 'my-heater'),                          'valid MATLAB identifier'
    'keyword',     @(p) setfield(p, 'name', 'end'),                                'valid MATLAB identifier'
    'commit',      @(p) setfield(p, 'toolkit', setfield(p.toolkit, 'commit', 'abc')), '40-character'
    'watchdog lo', @(p) setfield(p, 'watchdog_ms', 10),                            'watchdog_ms'
    'watchdog hi', @(p) setfield(p, 'watchdog_ms', 9000),                          'watchdog_ms'
    'list',        @(p) setfield(p, 'modules', 3),                                 'modules: must be a list'
    };
for k = 1:size(cases, 1)
    p = cases{k, 2}(good_project());
    tc.verifyError(@() tk.validate(p), 'toolkit:invalid', cases{k, 1});
    try
        tk.validate(p);
    catch me
        tc.verifySubstring(me.message, cases{k, 3}, cases{k, 1});
    end
end
tc.verifyError(@() tk.validate(setfield(good_project(), 'schema', 2)), 'toolkit:newerSchema');
% a new name must not exist on the path (a toolkit function / model)
tc.verifyError(@() tk.validate(setfield(good_project(), 'name', 'pil_target'), true), 'toolkit:invalid');
tc.verifyError(@() tk.validate(setfield(good_project(), 'name', 'pil_target'), {'pil_target'}), 'toolkit:invalid');
tk.validate(setfield(good_project(), 'name', 'pil_target'));     % existing project: allowed
end

function p = good_project()
p = struct('schema', 1, 'name', 'heater', 'board', 'pico', ...
    'toolkit', struct('url', 'https://github.com/ernsoylu/toolkit.git', 'ref', 'v0.1.0', 'commit', repmat('a', 1, 40)), ...
    'tasks', {{struct('name', 'fast', 'period', 0.01)}}, 'modules', {{}}, 'interfaces', {{}}, ...
    'assign', struct(), 'connections', {{}}, 'watchdog_ms', 500);
end

function p = add_task(p, name, period)
p.tasks{end+1} = struct('name', name, 'period', period);
end

function testValidateConnections(tc)
[p, ports] = heater_project();
tk.validate(p, {}, ports);
p2 = p;
p2.interfaces{end+1} = struct('name', 'count', 'kind', 'CNT', 'edge', 'rising', 'max_freq', 1000);
tk.validate(p2, {}, ports);                        % an interface nobody reads: build level, not edit
cases = {
    'global name', @(p) add(p, 'modules', struct('name', 'temp_in', 'task', 'fast')),  'already used'
    'module io',   @(p) add(p, 'modules', struct('name', 'io', 'task', 'fast')),       'reserved'
    'task',        @(p) add(p, 'modules', struct('name', 'm3', 'task', 'medium')),     'unknown task'
    'kind',        @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'XYZ')),      'unknown kind'
    'DI freq',     @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'DI', 'freq', 10)), 'freq: unknown field'
    'PWMO freq',   @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'PWMO', 'safe', 0)), 'freq: missing'
    'PWMO safe',   @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'PWMO', 'freq', 10, 'safe', 150)), 'safe: must be a number in [0, 100]'
    'DO init',     @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'DO', 'init', 1)), 'true or false'
    'CNT edge',    @(p) add(p, 'interfaces', struct('name', 'x', 'kind', 'CNT', 'edge', 'up', 'max_freq', 1)), 'rising / falling / both'
    'io -> io',    @(p) conn(p, 'io.start_btn', 'io.status_led'),                     'connects two interfaces'
    'two prod',    @(p) conn(p, 'io.temp_in', 'temp_scale.temp_in'),                  'already has a producer'
    'type',        @(p) conn(setfield(p, 'connections', p.connections([1 3])), 'io.temp_in', 'heater_ctrl.temp'), 'does not match'
    'direction',   @(p) conn(p, 'heater_ctrl.temp', 'io.heater_pwm'),                 'cannot be a producer'
    'out as cons', @(p) conn(p, 'io.temp_in', 'temp_scale.temp'),                     'cannot be a consumer'
    'no module',   @(p) conn(p, 'nope.x', 'heater_ctrl.temp'),                        'no module "nope"'
    'no port',     @(p) conn(p, 'temp_scale.nope', 'heater_ctrl.temp'),               'has no port nope'
    'no iface',    @(p) conn(p, 'io.nope', 'heater_ctrl.temp'),                       'no interface port'
    'assign',      @(p) setfield(p, 'assign', struct('pico', struct('nope', struct('pin', 2)))), 'no interface "nope"'
    'assign brd',  @(p) setfield(p, 'assign', struct('uno', struct())),               'unknown board'
    };
for k = 1:size(cases, 1)
    q = cases{k, 2}(p);
    try
        tk.validate(q, {}, ports);
        tc.verifyFail([cases{k, 1} ': accepted']);
    catch me
        tc.verifyEqual(me.identifier, 'toolkit:invalid', cases{k, 1});
        tc.verifySubstring(me.message, cases{k, 3}, cases{k, 1});
    end
end
end

function testEndpointsPwmi(tc)
p = good_project();
p.interfaces = {struct('name', 'speed', 'kind', 'PWMI', 'max_freq', 1000, 'timeout', 0.5)};
e = tk.endpoints(p, struct());
tc.verifyEqual({e.name}, {'io.speed', 'io.speed_freq', 'io.speed_ok'});
tc.verifyEqual({e.type}, {'PctScal0p01_u16', 'FreqScal0p1_u32', 'boolean'});
tc.verifyEqual(unique({e.role}), {'producer'});
end

function testWiring(tc)
[p, ports] = heater_project();                    % fast 0.01, slow 0.1; section 1 example
w = tk.wiring(p, ports);
e = containers.Map(strcat({w.edges.src}, '>', {w.edges.dst}), {w.edges.rt});
tc.verifyEqual(double(e.Count), 3);
tc.verifyFalse(e('io.temp_in>temp_scale.temp_in'), 'input at its owner task rate');
tc.verifyTrue(e('temp_scale.temp>heater_ctrl.temp'), 'slow -> fast');
tc.verifyFalse(e('heater_ctrl.heater_pwm>io.heater_pwm'), 'outport at its producer rate');
tc.verifyEqual(w.owner.temp_in, 2);
tc.verifyEmpty(w.unused_out);
tc.verifyEmpty(w.open_in);
tc.verifyEqual({w.undriven.name}, {'io.status_led'});
tc.verifyEqual({w.unowned.name}, {'io.start_btn'});
% build-level findings are warnings at generate
q = add(p, 'modules', struct('name', 'mon', 'task', 'fast'));
ports.mon = struct('in', struct('name', 'temp_in', 'type', 'mUScal0p1_u16', 'dims', '1'), 'out', struct('name', {}, 'type', {}, 'dims', {}));
q = conn(q, 'io.temp_in', 'mon.temp_in');
q = add_task(q, 'idle', 0.2);
w = tk.wiring(q, ports);
tc.verifyEqual(w.owner.temp_in, 1, 'owner = fastest consumer task');
tc.verifyTrue(any(contains(w.warnings, 'consumed by tasks fast, slow')));
tc.verifyTrue(any(contains(w.warnings, 'task idle has no module')));
e = containers.Map(strcat({w.edges.src}, '>', {w.edges.dst}), {w.edges.rt});
tc.verifyTrue(e('io.temp_in>temp_scale.temp_in'), 'slow consumer of a fast-owned input');
% a cycle inside one task; across tasks it is fine (Rate Transition)
q = p;
q.modules{1}.task = 'fast';
ports2 = ports;
ports2.heater_ctrl.out(end+1) = struct('name', 'back', 'type', 'mUScal0p1_u16', 'dims', '1');
q.connections{1} = struct('producer', 'heater_ctrl.back', 'consumer', 'temp_scale.temp_in');
tc.verifyError(@() tk.wiring(q, ports2), 'toolkit:invalid');
q.modules{1}.task = 'slow';
w = tk.wiring(q, ports2);
tc.verifyEqual(sum([w.edges.rt]), 2);
% C symbols: PWMI speed emits speed_freq
q = add(p, 'interfaces', struct('name', 'speed', 'kind', 'PWMI', 'max_freq', 100, 'timeout', 1));
q = add(q, 'interfaces', struct('name', 'speed_freq', 'kind', 'DI'));
tc.verifyError(@() tk.wiring(q, ports), 'toolkit:invalid');
q = add(p, 'interfaces', struct('name', 'vTaskDelay', 'kind', 'DI'));
tc.verifyError(@() tk.wiring(q, ports), 'toolkit:invalid');
end

function [p, ports] = heater_project()
% the example of docs/manager_design.md sections 1 and 3, with synthetic module ports
p = add_task(good_project(), 'slow', 0.1);
p.modules = {struct('name', 'temp_scale', 'task', 'slow'), struct('name', 'heater_ctrl', 'task', 'fast')};
p.interfaces = {struct('name', 'temp_in', 'kind', 'AIN'), ...
    struct('name', 'heater_pwm', 'kind', 'PWMO', 'freq', 1000, 'safe', 0), ...
    struct('name', 'start_btn', 'kind', 'DI'), ...
    struct('name', 'status_led', 'kind', 'DO', 'init', false, 'safe', false)};
p.assign = struct('pico', struct('temp_in', struct('pin', 26)));
p.connections = {struct('producer', 'io.temp_in', 'consumer', 'temp_scale.temp_in'), ...
    struct('producer', 'temp_scale.temp', 'consumer', 'heater_ctrl.temp'), ...
    struct('producer', 'heater_ctrl.heater_pwm', 'consumer', 'io.heater_pwm')};
pt = @(n, t) struct('name', n, 'type', t, 'dims', '1');
ports.temp_scale = struct('in', pt('temp_in', 'mUScal0p1_u16'), 'out', pt('temp', 'TempScal0p01_s16'));
ports.heater_ctrl = struct('in', pt('temp', 'TempScal0p01_s16'), 'out', pt('heater_pwm', 'PctScal0p01_u16'));
end

function p = add(p, f, s)
p.(f){end+1} = s;
end

function p = conn(p, a, b)
p.connections{end+1} = struct('producer', a, 'consumer', b);
end

% ------------------------------------------------------------------ pins, PWM, conversions, manifest
function testPinRules(tc)
[p, ports] = heater_project();
p.assign.pico = struct('temp_in', struct('pin', 26, 'vref_mv', 3000), 'heater_pwm', struct('pin', 15, 'invert', true), ...
    'start_btn', struct('pin', 2, 'pull', 'up', 'invert', true), 'status_led', struct('onboard', 'led'));
tk.validate(p, {}, ports);
[a, fit] = tk.assignments(p, 'pico');
tc.verifyEqual({a.name}, {'temp_in', 'heater_pwm', 'start_btn', 'status_led'});
tc.verifyEqual([a(1).adc a(1).vref_mv], [0 3000]);
tc.verifyEqual([a(2).pwm.slice a(2).pwm.chan a(2).pwm.div16 a(2).pwm.top], [7 1 31 64516]);
tc.verifyEqual(a(3).pull, 'up');
tc.verifyEqual({a(4).pin, a(4).onboard, a(1).onboard}, {25, 'led', ''}, 'the on-board LED is GP25');
tc.verifyEqual(tk.pin_ranges(fit('AIN')), 'GP26..GP28');
tc.verifyEqual(tk.pin_ranges(fit('DI')), 'GP0..GP22, GP26..GP28');
tc.verifyEqual(tk.pin_ranges(fit('DO')), 'GP0..GP22, GP26..GP28', 'GP25 is the on-board LED: onboard:led only');
tc.verifyEqual(tk.pin_ranges(fit('ENC')), 'GP0..GP21, GP26..GP27', 'B = A + 1');
[~, z] = tk.assignments(setfield(p, 'assign', struct()), 'rp2040_zero'); %#ok<SFLD>
tc.verifyEqual(tk.pin_ranges(z('DO')), 'GP0..GP15, GP17..GP29', 'GP16 drives the status LED');
tc.verifyEqual(tk.pin_ranges(z('AIN')), 'GP26..GP29');
p.interfaces{end+1} = struct('name', 'fan_pwm', 'kind', 'PWMO', 'freq', 25000, 'safe', 0);
p.interfaces{end+1} = struct('name', 'flow', 'kind', 'CNT', 'edge', 'rising', 'max_freq', 100);
p.interfaces{end+1} = struct('name', 'dac', 'kind', 'AOUT', 'init', 0, 'safe', 0);
set = @(p, n, s) setfield(p, 'assign', setfield(p.assign, 'pico', setfield(p.assign.pico, n, s))); %#ok<SFLD>
cases = {
    'AIN pin',     set(p, 'temp_in', struct('pin', 2)),                     'does not fit kind AIN'
    'pin twice',   set(p, 'fan_pwm', struct('pin', 2)),                     'already used by'
    'not a pin',   set(p, 'fan_pwm', struct('pin', 23)),                    'does not fit kind PWMO'
    'GPn+16',      set(set(p, 'heater_pwm', struct('pin', 0)), 'fan_pwm', struct('pin', 16)), 'same PWM channel'
    'slice freq',  set(p, 'fan_pwm', struct('pin', 14)),                    'another frequency'
    'DI setting',  set(p, 'start_btn', struct('pin', 2, 'vref_mv', 3000)),  'unknown field'
    'pull',        set(p, 'start_btn', struct('pin', 2, 'pull', 'high')),   'up / down / none'
    'vref',        set(p, 'temp_in', struct('pin', 26, 'vref_mv', 7000)),   'vref_mv'
    'AOUT',        set(p, 'dac', struct('pin', 3)),                         'no DAC'
    'no pin',      set(p, 'temp_in', struct('vref_mv', 3000)),              'pin: missing'
    'LED by pin',  set(p, 'status_led', struct('pin', 25)),                 'onboard:led'
    'LED as DI',   set(set(p, 'status_led', struct('pin', 3)), 'start_btn', struct('onboard', 'led')), 'can be DO / PWMO, not DI'
    'no resource', set(p, 'status_led', struct('onboard', 'lamp')),         'has no on-board "lamp" (it has: led)'
    'pin and ob',  set(p, 'status_led', struct('onboard', 'led', 'pin', 3)), 'both given'
    'LED twice',   set(p, 'fan_pwm', struct('onboard', 'led')),             'already used by'
    };
for k = 1:size(cases, 1)
    try
        tk.validate(cases{k, 2}, {}, ports);
        tc.verifyFail([cases{k, 1} ': accepted']);
    catch me
        tc.verifyEqual(me.identifier, 'toolkit:invalid', cases{k, 1});
        tc.verifySubstring(me.message, cases{k, 3}, cases{k, 1});
    end
end
tk.validate(set(p, 'flow', struct('pin', 3, 'pull', 'down', 'invert', true)), {}, ports);
% M2 kinds: PWMI budget, ENC pins, PIO state machines and program slots
p.interfaces{end+1} = struct('name', 'spd1', 'kind', 'PWMI', 'max_freq', 15000, 'timeout', 0.1);
p.interfaces{end+1} = struct('name', 'spd2', 'kind', 'PWMI', 'max_freq', 6000, 'timeout', 0.1);
p.interfaces{end+1} = struct('name', 'wheel', 'kind', 'ENC', 'max_freq', 1000);
m2 = {
    'PWMI budget', set(set(p, 'spd1', struct('pin', 4)), 'spd2', struct('pin', 5)), '42000 edges/s'
    'ENC GP22',    set(p, 'wheel', struct('pin', 22)),                     'does not fit kind ENC'
    'ENC B used',  set(p, 'wheel', struct('pin', 1)),                      'GP2 is already used by start_btn'
    'ENC swap',    set(p, 'wheel', struct('pin', 4, 'swap', 1)),           'true or false'
    };
for k = 1:size(m2, 1)
    try
        tk.validate(m2{k, 2}, {}, ports);
        tc.verifyFail([m2{k, 1} ': accepted']);
    catch me
        tc.verifyEqual(me.identifier, 'toolkit:invalid', m2{k, 1});
        tc.verifySubstring(me.message, m2{k, 3}, m2{k, 1});
    end
end
tk.validate(set(set(p, 'spd1', struct('pin', 4)), 'wheel', struct('pin', 6, 'swap', true)), {}, ports);
bad = p;
bad.interfaces{end}.max_freq = 2e6;
tc.verifyError(@() tk.validate(bad, {}, ports), 'toolkit:invalid', 'ENC max_freq above 1 MHz');
bad = p;
bad.interfaces{end-2}.max_freq = 30000;
tc.verifyError(@() tk.validate(bad, {}, ports), 'toolkit:invalid', 'PWMI max_freq above 20 kHz');
% PIO: [ENC CNT] counts that fit / do not fit, pico (8 state machines) and rp2040_zero (7, PIO0 has
% the status light: ENC and CNT programs do not fit there together)
fitsP = {'pico', 8, 0; 'pico', 0, 8; 'pico', 2, 6; 'pico', 3, 1; 'rp2040_zero', 1, 6; 'rp2040_zero', 2, 5; 'rp2040_zero', 7, 0};
for k = 1:size(fitsP, 1)
    a = tk.assignments(counters(fitsP{k, :}), fitsP{k, 1});
    pio = vertcat(a.pio);
    tc.verifyEqual(size(unique(pio, 'rows'), 1), fitsP{k, 2} + fitsP{k, 3}, 'one state machine each');
    if strcmp(fitsP{k, 1}, 'rp2040_zero')
        tc.verifyFalse(ismember([0 0], pio, 'rows'), 'PIO0 SM0 is the status light');
        tc.verifyFalse(any(pio(strcmp({a.kind}, 'ENC'), 1) == 0) && any(pio(strcmp({a.kind}, 'CNT'), 1) == 0), ...
            'ENC and CNT together in PIO0 with the status light');
    end
end
for c = {'pico', 0, 9; 'pico', 5, 4; 'rp2040_zero', 0, 8; 'rp2040_zero', 4, 4}'
    tc.verifyError(@() tk.assignments(counters(c{:}), c{1}), 'toolkit:invalid', sprintf('%s %d ENC %d CNT', c{:}));
end
% CNT / ENC deltas are exact below 2^31 per read: the kind ranges guarantee it (kinds.m)
mx = max([tk.kinds('CNT').set{2, 5}, tk.kinds('ENC').set{1, 5}]);
tc.verifyLessThan(2 * mx * 60, 2^31);
% PWM: lowest frequency, resolution, accuracy
c = tk.pwm(1000, 125e6);
tc.verifyLessThan(abs(c.achieved - 1000), 0.01);
c = tk.pwm(8, 125e6);
tc.verifyLessThanOrEqual(c.div16, 4095);
tc.verifyError(@() tk.pwm(7, 125e6), 'toolkit:invalid');
tc.verifyEqual(tk.pwm(1.25e6, 125e6).top, 100);
tc.verifyError(@() tk.pwm(1.3e6, 125e6), 'toolkit:invalid');
end

function p = counters(board, ne, nc)
% a project with ne ENC and nc CNT interfaces assigned on BOARD
p = good_project();
p.board = board;
pins = setdiff(tk.boards(board).gpio, [25 16]);
s = struct();
for k = 1:ne + nc
    n = sprintf('c%d', k);
    if k <= ne
        p.interfaces{end+1} = struct('name', n, 'kind', 'ENC', 'max_freq', 1000);
        s.(n) = struct('pin', pins(2 * k - 1));
    else
        p.interfaces{end+1} = struct('name', n, 'kind', 'CNT', 'edge', 'rising', 'max_freq', 1000);
        s.(n) = struct('pin', pins(ne + k));
    end
end
p.assign = struct(board, s);
end

function testBoardRulesGolden(tc)
% the chip / board data files give the v0.2.0 pin rules (tests/board_rules_golden.json, made from
% the old hardcoded table): pins that fit each kind, pads, status light, clock, ADC, PWMI budget.
% A board in the golden must keep its rules; boards added since are checked by their own tests.
% Change the golden only for an intended rule change: jsonencode(board_rules(...), 'PrettyPrint', true).
g = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), 'board_rules_golden.json')));
n = fieldnames(g)';
% intended change since v0.2.0 (C0 step 3): GP25 is the on-board LED, assigned as onboard:led
g.pico.fit.DO = 'GP0..GP22, GP26..GP28';
g.pico.fit.PWMO = g.pico.fit.DO;
tc.verifyEqual(board_rules(n), g);
% bare chip: every GPIO, all four ADC inputs, the generic boot stage 2
[~, fit] = tk.assignments(struct('interfaces', {{}}), 'rp2040');
tc.verifyEqual(cellfun(@(k) tk.pin_ranges(fit(k)), {'DI', 'AIN', 'ENC'}, 'UniformOutput', false), ...
    {'GP0..GP29', 'GP26..GP29', 'GP0..GP28'});
b = tk.boards('rp2040');
tc.verifyEqual({b.pico_board, b.boot2, b.ws2812}, {'none', 'boot2_generic_03h', []});
% ESP32: the module's pads, the HW-394 header (GPIO2 its LED, GPIO0 only on the BOOT button); ADC1 pins only
w = tk.boards('esp32_wroom_32d');
h = tk.boards('hw394');
tc.verifyEqual({w.target, tk.pin_ranges(w.gpio), tk.pin_ranges(w.adc)}, ...
    {'esp32', 'GP0, GP2, GP4..GP5, GP12..GP19, GP21..GP23, GP25..GP27, GP32..GP36, GP39', 'GP32..GP36, GP39'});
tc.verifyEqual(setdiff(w.gpio, h.gpio), [0 2]);
tc.verifyEqual({h.resources.name; h.resources.pins}, {'led', 'boot'; 2, 0});
p = struct('interfaces', {{struct('name', 'led', 'kind', 'DO', 'init', false, 'safe', false)}}, ...
    'assign', struct('hw394', struct('led', struct('pin', 2))));
tc.verifyError(@() tk.assignments(p, 'hw394'), 'toolkit:notImplemented');
end

function g = board_rules(names)
p = struct('interfaces', {{}});
g = struct();
for nm = names
    b = tk.boards(nm{1});
    f = {'target', 'pico_board', 'pads', 'ws2812', 'clk_sys_hz', 'vref_mv', 'adc_full', 'pwmi_budget'};
    r = cell2struct(cellfun(@(x) b.(x), f, 'UniformOutput', false), f, 2);
    r.pads = tk.pin_ranges(r.pads);
    if ~strcmp(b.target, 'esp8266')
        [~, fit] = tk.assignments(p, b.name);
        for k = {tk.kinds().name}, r.fit.(k{1}) = tk.pin_ranges(fit(k{1})); end
    end
    g.(b.name) = r;
end
g = jsondecode(jsonencode(g));       % same shapes as the file (columns, [] for null)
end

function testToolkitStf(tc)
% toolkit_ert.tlc (Model Settings > Toolkit) on ToolkitERT: switching the system target file resets
% code options to ERT defaults; tk.stf puts each back, so nothing else differs
base = getValue(getEntry(getSection(Simulink.data.dictionary.open('toolkit.sldd'), 'Configurations'), 'ToolkitERT'));
c = tk.stf(base);
tc.verifyEqual(get_param(c, 'SystemTargetFile'), 'toolkit_ert.tlc');
tc.verifyEqual(get_param(c, 'IsERTTarget'), 'on');
n = fieldnames(get_param(base, 'ObjectParameters'));
tc.verifyEqual(setdiff(fieldnames(get_param(c, 'ObjectParameters')), n), {'TkBoard'; 'TkWatchdogMs'});
d = {};
for i = 1:numel(n)
    if any(strcmp(n{i}, {'Name', 'SystemTargetFile'})), continue; end
    try
        v = get_param(base, n{i});
    catch                                           % not applicable to ToolkitERT's settings
        continue
    end
    if ~isequal(v, get_param(c, n{i})), d{end+1} = n{i}; end %#ok<AGROW>
end
tc.verifyEmpty(d, 'options that differ from ToolkitERT');
end

function testIoMath(tc)
% the C conversions of io_map.c (io_math.h), compiled and run on the host
d = tempname;
mkdir(d);
cleanup = onCleanup(@() rmdir(d, 's'));
tk.template('rp2040/io_math.h', fullfile(d, 'io_math.h'), struct('header', 'test'));
tk.write_text(fullfile(d, 't.c'), sprintf([ ...
    '#include <stdio.h>\n#include "io_math.h"\nint main(void) {\n' ...
    '  unsigned d[] = {0, 5000, 10000, 12000, 65535}; unsigned top[] = {64516, 65535, 100};\n' ...
    '  for (int j = 0; j < 3; j++) for (int i = 0; i < 5; i++) printf("%%u ", io_pwm_level(d[i], top[j]));\n' ...
    '  unsigned c[] = {0, 2048, 4095}; unsigned v[] = {3300, 3000, 6553};\n' ...
    '  for (int j = 0; j < 3; j++) for (int i = 0; i < 3; i++) printf("%%u ", io_ain_mv10(c[i], v[j], 4095));\n' ...
    '  return 0;\n}\n']));
tk.run({'cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-o', fullfile(d, 't'), fullfile(d, 't.c')});
got = str2num(tk.run({fullfile(d, 't')})); %#ok<ST2NM>
top = [64516 65535 100];
lvl = floor(min([0 5000 10000 12000 65535], 10000)' * top / 10000);    % 120 % and above clamp
cnt = [0 2048 4095];
mv = floor((cnt' * [3300 3000 6553] * 10 + 2047) / 4095);
tc.verifyEqual(got, [lvl(:)' mv(:)']);
tc.verifyEqual(got([3 8 13]), top, '100 % = top: always high');
tc.verifyEqual(got(18), 33000, '4095 counts = vref');
end

function testDeadlineMath(tc)
% monitor deadline check of main.c (io_deadline_missed), compiled and run on the host: the
% 32-bit `runs` counter wraps after 49.7 days at 1 ms; the wrap must never look like a miss
d = tempname;
mkdir(d);
cleanup = onCleanup(@() rmdir(d, 's'));
tk.template('rp2040/io_math.h', fullfile(d, 'io_math.h'), struct('header', 'test'));
W = 2^32;
% now_us, completed releases (exact, before the mod 2^32), period_us, slack_us
c = [0 0 1000 1000; 1000 0 1000 1000; 2000 0 1000 1000; 2001 0 1000 1000; 2001 1 1000 1000
     (W+3)*1000+500 W+3 1000 1000              % wrapped, on time (old check: a fault)
     W*1000+500 W-1 1000 1000                  % runs = 0xFFFFFFFF, on time (old check: a fault)
     W*1000+2000 W-1 1000 1000; W*1000+2001 W-1 1000 1000   % last on-time instant, first late one
     (W+5)*1000+1001 W+3 1000 1000             % wrapped, two releases late
     (W+3)*10000+11000 W+3 10000 1000; (W+3)*10000+11001 W+3 10000 1000];
want = c(:, 1) > (c(:, 2) + 1) .* c(:, 3) + c(:, 4);                    % exact below 2^53
rows = strjoin(compose('{%.0full, %.0full, %.0full, %.0full}', [c(:, 1) mod(c(:, 2), W) c(:, 3:4)]), ', ');
tk.write_text(fullfile(d, 't.c'), sprintf(['#include <stdio.h>\n#include "io_math.h"\n' ...
    'static const unsigned long long C[][4] = {%s};\nint main(void) {\n' ...
    '  for (unsigned i = 0; i < sizeof C / sizeof C[0]; i++)\n' ...
    '    printf("%%d ", (int)io_deadline_missed(C[i][0], (uint32_t)C[i][1], (uint32_t)C[i][2], (uint32_t)C[i][3]));\n' ...
    '  return 0;\n}\n'], rows));
tk.run({'cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-o', fullfile(d, 't'), fullfile(d, 't.c')});
got = logical(str2num(tk.run({fullfile(d, 't')}))); %#ok<ST2NM>
tc.verifyEqual(got, want');
end

function testInputMath(tc)
% CNT / ENC deltas and the PWMI state machine of io_math.h, compiled and run on the host
d = tempname;
mkdir(d);
cleanup = onCleanup(@() rmdir(d, 's'));
tk.template('rp2040/io_math.h', fullfile(d, 'io_math.h'), struct('header', 'test'));
% CNT: a random pin waveform through the tk_cnt semantics (start in `high` with X = 0, every edge
% counts X down, mod 2^32), read at random points; oracle = rising / falling edges seen
rng(7);
lvl = rand(1, 4000) > 0.5;
x = 0; prev = []; up = 0; dn = 0; cur = 1;
rows = zeros(0, 5);                                  % prev, now, all, rising, falling
for k = 1:numel(lvl)
    if lvl(k) ~= cur
        x = mod(x - 1, 2^32);
        if ~isempty(prev), up = up + lvl(k); dn = dn + ~lvl(k); end
        cur = lvl(k);
    end
    if k == 1 || rand < 0.05
        if ~isempty(prev), rows(end+1, :) = [prev x up + dn up dn]; end %#ok<AGROW>
        prev = x; up = 0; dn = 0;
    end
end
big = 3e9 + 1;                                       % far beyond 2^31 edges: still exact mod 2^32
rows(end+1, :) = [5 mod(5 - big, 2^32) big ceil(big / 2) floor(big / 2)];   % 5 odd: low -> first edge rises
rows(end+1, :) = [4 mod(4 - big, 2^32) big floor(big / 2) ceil(big / 2)];
enc = [5 2^32-2 0 7; 2^32-2 5 0 -7; 5 2^32-2 1 -7; 0 2^31-1 0 -(2^31-1); 7 7 1 0];   % prev, now, swap, counts
src = sprintf(['#include <stdio.h>\n#include "io_math.h"\nstatic const unsigned long C[][2] = {%s};\n' ...
    'static const unsigned long E[][3] = {%s};\nint main(void) {\n' ...
    '  for (unsigned i = 0; i < sizeof C / sizeof C[0]; i++) for (unsigned m = 0; m < 3; m++)\n' ...
    '    printf("%%lu ", (unsigned long)io_cnt_pulses((uint32_t)C[i][0], (uint32_t)C[i][1], m));\n' ...
    '  for (unsigned i = 0; i < sizeof E / sizeof E[0]; i++)\n' ...
    '    printf("%%ld ", (long)io_enc_counts((uint32_t)E[i][0], (uint32_t)E[i][1], E[i][2] != 0u));\n' ...
    '  printf("\\n");\n%s  return 0;\n}\n'], ...
    strjoin(compose('{%.0ful, %.0ful}', rows(:, 1:2)), ', '), strjoin(compose('{%.0ful, %.0ful, %.0ful}', enc(:, 1:3)), ', '), ...
    pwmi_driver());
tk.write_text(fullfile(d, 't.c'), src);
tk.run({'cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-o', fullfile(d, 't'), fullfile(d, 't.c')});
out = splitlines(strtrim(tk.run({fullfile(d, 't')})));
got = sscanf(out{1}, '%f')';
n = size(rows, 1);
tc.verifyGreaterThan(n, 100);
tc.verifyEqual(got(1:3 * n), reshape(rows(:, 3:5)', 1, []), 'CNT: every / rising / falling edges');
tc.verifyEqual(got(3 * n + 1:end), enc(:, 4)', 'ENC: wrap both ways, swap');
% PWMI: timeout 100 ms, limit 4 edges per window; each line: label, then the values printed
want = {
    'start',    [0 0 0]                     % nothing yet: not ok, duty by level 0, freq 0
    'period',   [1 2500 10000]              % rise 1000, fall 1250, rise 2000: 1 kHz, 25 %
    'round',    [1 3333 3333333]            % period 3 us, high 1 us: rounded
    'timeout',  [0 10000 0]                 % 100.001 ms without an edge, level high
    'gap',      [0 0 0]                     % first rise after a gap > timeout: no period
    'resume',   [1 5000 5000]               % the next period counts again (500 Hz)
    'block',    [1 1 0 0]                   % 4 edges counted, 5th in one window: blocked (1), not ok, freq 0
    'early',    0                           % no retry 50 ms after the block
    'retry',    1                           % retried 100 ms after
    'fault',    2                           % over again >= timeout after it first went over
    'clean',    [1 0 1]                     % other input: retried, cleared by a clean window, over again: 1, not 2
    };
for k = 1:size(want, 1)
    l = out{k + 1};
    tc.verifyTrue(startsWith(l, [want{k, 1} ' ']), sprintf('line %d: %s', k + 1, l));
    tc.verifyEqual(sscanf(l(numel(want{k, 1}) + 2:end), '%f')', want{k, 2}, want{k, 1});
end
end

function testPioPrograms(tc)
% the pre-assembled PIO words in io_map.c = pioasm of templates/rp2040/counters.pio (needs the
% pioasm built for the firmware level, work/pioasm)
r = fileparts(fileparts(mfilename('fullpath')));
pa = fullfile(r, 'work', 'pioasm', 'pioasm', 'pioasm');
tc.assumeTrue(isfile(pa), 'no pioasm in work/pioasm');
t = fullfile(r, 'manager', 'templates', 'rp2040');
out = tk.run({'env', '-u', 'LD_LIBRARY_PATH', pa, '-o', 'c-sdk', fullfile(t, 'counters.pio'), '/dev/stdout'});
c = fileread(fullfile(t, 'io_map.c'));
for n = {'cnt', 'enc'}
    w = regexp(out, ['tk_' n{1} '_program_instructions\[\] = \{(.*?)\};'], 'tokens', 'once');
    a = regexp(c, ['io_' n{1} '_insn\[\] = \{[^\n]*\n(.*?)\};'], 'tokens', 'once');
    tc.verifyEqual(regexp(a{1}, '0x[0-9a-f]{4}', 'match'), regexp(w{1}, '0x[0-9a-f]{4}', 'match'), n{1});
end
end

function t = pwmi_driver()
% C statements for testInputMath: the PWMI scenario lines
t = [ ...
    '  io_pwmi_t s = { .timeout_us = 100000u, .limit = 4u }; uint16_t du; uint32_t fr; int ok;\n' ...
    '#define V(lab, now, lvl) ok = io_pwmi_value(&s.pub, now, s.timeout_us, lvl, &du, &fr); ' ...
    'printf(lab " %%d %%u %%lu\\n", ok, (unsigned)du, (unsigned long)fr)\n' ...
    '  V("start", 0, 0);\n' ...
    '  io_pwmi_edge(&s, 1000, 1); io_pwmi_edge(&s, 1250, 0); io_pwmi_edge(&s, 2000, 1); V("period", 2100, 0);\n' ...
    '  io_pwmi_tick(&s, 2500); io_pwmi_edge(&s, 3000, 0); io_pwmi_edge(&s, 3000, 1); io_pwmi_edge(&s, 3001, 0); io_pwmi_edge(&s, 3003, 1);\n' ...
    '  V("round", 3004, 0);\n' ...
    '  io_pwmi_tick(&s, 4000); V("timeout", 103004, 1);\n' ...
    '  io_pwmi_tick(&s, 200000); io_pwmi_edge(&s, 200500, 0); io_pwmi_edge(&s, 300000, 1); V("gap", 300001, 0);\n' ...
    '  io_pwmi_edge(&s, 301000, 0); io_pwmi_edge(&s, 302000, 1); V("resume", 302001, 0);\n' ...
    '  io_pwmi_tick(&s, 400000); int r[5]; for (int i = 0; i < 5; i++) r[i] = io_pwmi_edge(&s, 400100u + 10u * i, i & 1);\n' ...
    '  ok = io_pwmi_value(&s.pub, 400200, s.timeout_us, 0, &du, &fr); printf("block %%d %%d %%d %%lu\\n", r[3] == 0, r[4], ok, (unsigned long)fr);\n' ...
    '  printf("early %%d\\n", io_pwmi_tick(&s, 450140));\n' ...
    '  printf("retry %%d\\n", io_pwmi_tick(&s, 500140));\n' ...
    '  for (int i = 0; i < 5; i++) { r[i] = io_pwmi_edge(&s, 500200u + 10u * i, i & 1); } printf("fault %%d\\n", r[4]);\n' ...
    '  io_pwmi_t c = { .timeout_us = 100000u, .limit = 4u }; for (int i = 0; i < 5; i++) r[i] = io_pwmi_edge(&c, 1000u + i, i & 1);\n' ...
    '  int a = io_pwmi_tick(&c, 101004); io_pwmi_tick(&c, 102004); int o = c.over;\n' ...
    '  for (int i = 0; i < 5; i++) { r[i] = io_pwmi_edge(&c, 300000u + i, i & 1); } printf("clean %%d %%d %%d\\n", a, o, r[4]);\n'];
t = sprintf(t);
end

function testInputHash(tc)
r = tempname;
cleanup = onCleanup(@() rmdir(r, 's'));
p = good_project();
p.modules = {struct('name', 'm1', 'task', 'fast')};
for f = {'project.json', 'sldd/heater.sldd', 'sldd/heater_gen.sldd', 'modules/m1/m1.slx', 'modules/m1/lut.m', ...
         'wrapper/heater_wrapper.slx', 'target/rp2040/main.c', 'README.md', 'tests/t.m'}
    d = fileparts(fullfile(r, f{1}));
    if ~isfolder(d), mkdir(d); end
    tk.write_text(fullfile(r, f{1}), f{1});
end
tools = struct('toolkit', 'abc', 'sdk', 'def', 'freertos', 'ghi', 'gcc', 'gcc 12.3', 'matlab', '25.2');
[h0, lst] = tk.input_hash(r, p, tools);
tc.verifyEqual(numel(lst), 7 + 5, '7 files + 5 tools');
changed = @(f) changes(tc, r, p, tools, h0, f);
tc.verifyTrue(changed('sldd/heater.sldd'), 'dictionary-only change');
tc.verifyTrue(changed('modules/m1/lut.m'), 'uncommitted module change');
tc.verifyTrue(changed('target/rp2040/main.c'));
tc.verifyFalse(changed('README.md'), 'unrelated file');
tc.verifyFalse(changed('tests/t.m'), 'unrelated file');
tc.verifyNotEqual(tk.input_hash(r, p, setfield(tools, 'sdk', 'xyz')), h0, 'SDK commit'); %#ok<SFLD>
end

function c = changes(~, r, p, tools, h0, f)
x = fileread(fullfile(r, f));
tk.write_text(fullfile(r, f), [x 'x']);
c = ~strcmp(tk.input_hash(r, p, tools), h0);
tk.write_text(fullfile(r, f), x);
end

% ------------------------------------------------------------------ arguments, shell quoting
function testArgs(tc)
d = struct('Freq', [], 'Yes', false, 'Path', '', 'Name', 'x');
[pos, o] = tk.args({"add", 'freq', '"0x10"', 'YES', 'true', 'path', '~/a b'}, d, 1);
tc.verifyEqual(pos, {'add'});
tc.verifyEqual(o.Freq, 16);
tc.verifyEqual(o.Yes, true);
tc.verifyEqual(o.Path, [getenv('HOME') '/a b']);
tc.verifyEqual(o.Name, 'x');
[~, o] = tk.args({'Freq', 1000, 'Yes', '0'}, d, 0);              % function syntax: typed values
tc.verifyEqual([o.Freq double(o.Yes)], [1000 0]);
tc.verifyError(@() tk.args({'Colour', 'red'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({'Freq'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({'Freq', 'fast'}, d, 0), 'toolkit:usage');
tc.verifyError(@() tk.args({}, d, 1), 'toolkit:usage');
end

function testRunQuoting(tc)
arg = 'a b''c $HOME `x` "q"; ls';
tc.verifyEqual(tk.run({'printf', '%s', arg}), arg);
[s, ~] = tk.run({'false'});
tc.verifyNotEqual(s, 0);
tc.verifyError(@() tk.run({'false'}), 'toolkit:command');
end

% ------------------------------------------------------------------ transaction
function testTxnRollback(tc)
r = tempname;
mkdir(fullfile(r, 'target', 'rp2040'));
cleanup = onCleanup(@() rmdir(r, 's'));
tk.write_text(fullfile(r, 'project.json'), 'old');
tk.write_text(fullfile(r, 'target', 'rp2040', 'keep.c'), 'keep');
tk.write_text(fullfile(r, 'target', 'rp2040', 'gone.c'), 'gone');
    function change()
        tk.write_text(fullfile(r, 'project.json'), 'new');
        tk.write_text(fullfile(r, 'target', 'rp2040', 'keep.c'), 'changed');
        delete(fullfile(r, 'target', 'rp2040', 'gone.c'));
        tk.write_text(fullfile(r, 'target', 'rp2040', 'added.c'), 'added');
        mkdir(fullfile(r, 'wrapper'));
        tk.write_text(fullfile(r, 'wrapper', 'w.slx'), 'w');
        error('test:fail', 'injected');
    end
tc.verifyError(@() tk.txn(r, {'project.json', 'wrapper', 'target'}, @change), 'test:fail');
tc.verifyEqual(fileread(fullfile(r, 'project.json')), 'old');
tc.verifyEqual(fileread(fullfile(r, 'target', 'rp2040', 'keep.c')), 'keep');
tc.verifyEqual(fileread(fullfile(r, 'target', 'rp2040', 'gone.c')), 'gone');
tc.verifyFalse(isfile(fullfile(r, 'target', 'rp2040', 'added.c')));
tc.verifyFalse(isfolder(fullfile(r, 'wrapper')));
tc.verifyFalse(isfolder(fullfile(r, 'work', 'txn')));
tk.txn(r, {'project.json'}, @() tk.write_text(fullfile(r, 'project.json'), 'committed'));
tc.verifyEqual(fileread(fullfile(r, 'project.json')), 'committed');
% a snapshot left by a crash is the only copy of the old state: refused, kept, nothing run
mkdir(fullfile(r, 'work', 'txn'));
tk.write_text(fullfile(r, 'work', 'txn', 'project.json'), 'before crash');
tc.verifyError(@() tk.txn(r, {'project.json'}, @() tk.write_text(fullfile(r, 'project.json'), 'x')), 'toolkit:txnPending');
tc.verifyEqual(fileread(fullfile(r, 'work', 'txn', 'project.json')), 'before crash');
tc.verifyEqual(fileread(fullfile(r, 'project.json')), 'committed');
end

% ------------------------------------------------------------------ toolkit new: rejections
function testNewRejects(tc)
r = tempname;
mkdir(r);
cleanup = onCleanup(@() rmdir(r, 's'));
ne = fullfile(r, 'full');
mkdir(ne);
tk.write_text(fullfile(ne, 'x'), 'x');
tc.verifyError(@() toolkit('new', ne), 'toolkit:folderNotEmpty');
tc.verifyError(@() toolkit('new', fullfile(r, 'my-heater')), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Board', 'uno'), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Tasks', 'fast:0.01, slow:0.025'), 'toolkit:invalid');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Tasks', 'fast'), 'toolkit:usage');
% a source with commits but no release tag
src = fullfile(r, 'notag');
tk.run({'git', 'init', '-q', src});
tk.run({'git', '-C', src, '-c', 'user.name=fixture', '-c', 'user.email=fixture@example.invalid', ...
    'commit', '-q', '--allow-empty', '-m', 'x'});
tk.run({'git', '-C', src, 'tag', 'v1.0'});                       % not vX.Y.Z
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', src), 'toolkit:noReleaseTag');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', src, 'Ref', 'v9.9.9'), 'toolkit:unknownRef');
tc.verifyError(@() toolkit('new', fullfile(r, 'heater'), 'Source', fullfile(r, 'none')), 'toolkit:unreachable');
% git missing from the PATH
path0 = getenv('PATH');
restore = onCleanup(@() setenv('PATH', path0));
setenv('PATH', r);
tc.verifyError(@() toolkit('new', fullfile(r, 'heater')), 'toolkit:missingTool');
setenv('PATH', path0);
tc.verifyEqual(sort({dir(r).name}), sort({'.', '..', 'full', 'notag'}), 'nothing written');
end

% ------------------------------------------------------------------ toolkit new: scenario
function testNewScenario(tc)
[dst, sha, r] = manager_fixture('base');
mb = fullfile(matlabroot, 'bin', 'matlab');

p = tk.json_read(fullfile(dst, 'project.json'));
tc.verifyEqual(p.name, 'heater');
tc.verifyEqual(p.toolkit.ref, 'v0.0.0');
tc.verifyEqual(p.toolkit.commit, sha);
tc.verifyEqual(cellfun(@(t) t.period, p.tasks), [0.01 0.05]);
tc.verifySubstring(fileread(fullfile(dst, '.gitmodules')), 'url = https://github.com/ernsoylu/toolkit.git');
readme = fileread(fullfile(dst, 'target', 'rp2040', 'README.md'));
tc.verifySubstring(readme, 'GENERATED by toolkit generate - do not edit (toolkit v0.0.0');
for f = {'heater.prj', 'README.md', 'buildfile.m', '.gitignore', 'sldd/heater.sldd', 'sldd/heater_gen.sldd'}
    tc.verifyTrue(isfile(fullfile(dst, f{1})), f{1});
end
[s, ~] = tk.run({'git', '-C', dst, 'rev-parse', '--verify', '-q', 'HEAD'});
tc.verifyNotEqual(s, 0, 'no commit without Commit true');
staged = tk.run({'git', '-C', dst, 'diff', '--cached', '--name-only'});
for f = {'project.json', 'toolkit', '.gitmodules', 'target/rp2040/README.md', 'sldd/heater.sldd'}
    tc.verifyTrue(any(strcmp(splitlines(staged), f{1})), ['staged: ' f{1}]);
end
st = splitlines(regexprep(tk.run({'git', '-C', dst, 'status', '--porcelain', '--untracked-files=all'}), '\s+$', ''));
tc.verifyEmpty(st(cellfun(@(x) numel(x) > 1 && x(2) ~= ' ', st)), 'everything staged, nothing untracked');

% opens in a fresh MATLAB: toolkit referenced, its manager and dictionaries resolve
res = fullfile(r, 'result.json');
m = ['p = openProject(' q(dst) '); r.refs = arrayfun(@(x) char(x.Project.Name), p.ProjectReferences, ''UniformOutput'', false);' ...
     ' r.which = which(''toolkit''); r.cache = Simulink.fileGenControl(''get'', ''CacheFolder'');' ...
     ' d = Simulink.data.dictionary.open(''heater.sldd''); r.sources = d.DataSources; close(d);' ...
     ' d = Simulink.data.dictionary.open(''heater.sldd''); r.dt = class(getValue(getEntry(getSection(d, ''Design Data''), ''NumScal0p01_s16''))); close(d);' ...
     ' fid = fopen(' q(res) ', ''w''); fwrite(fid, jsonencode(r)); fclose(fid);'];
[s, out] = tk.run({mb, '-batch', m});
tc.assertEqual(s, 0, out);
v = jsondecode(fileread(res));
tc.verifyEqual(cellstr(v.refs), {'toolkit'});
tc.verifyEqual(v.which, fullfile(dst, 'toolkit', 'manager', 'toolkit.m'));
tc.verifyEqual(v.cache, fullfile(dst, 'work', 'cache'));
tc.verifyEqual(sort(cellstr(v.sources)), {'heater_gen.sldd'; 'toolkit.sldd'});
tc.verifyEqual(v.dt, 'Simulink.NumericType', 'a toolkit type resolves through heater.sldd');
end

function testPhase2Scenario(tc)
% io / module / connect commands with failure injection, in a copy of the base project
manager_fixture('scenario', tc, 'phase2');
end

function testPhase3Scenario(tc)
% wrapper generation: S1 transfer sequences, initial values, idempotence, Model Advisor, rejections
manager_fixture('scenario', tc, 'phase3');
end

function testPhase4Scenario(tc)
% pins and target code at the Model level (no SDK): io assign / list, build NoFirmware
manager_fixture('scenario', tc, 'phase4');
end

function testPhase7Scenario(tc)
% ESP8266 placeholder: board switch, notImplemented, toolkit new Board esp8266 (no RP2040 tools)
manager_fixture('scenario', tc, 'phase7');
end

function testPhase6Scenario(tc)
% toolkit update: refusals, A -> B, a broken revision rolled back (build NoFirmware)
manager_fixture('scenario', tc, 'phase6');
end

function s = q(p)
% a MATLAB char literal
s = ['''' strrep(p, '''', '''''') ''''];
end
