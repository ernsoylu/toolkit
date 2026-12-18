function manager_scenario(phase)
%MANAGER_SCENARIO Scenario steps of toolkit_manager_test that need an open consumer project; run
%   by the test in a separate `matlab -batch` process opened on a project made by `toolkit new`
%   (this file comes from the fixture's toolkit submodule). Any failed check is an error, so the
%   process exits non-zero.
%   manager_scenario('phase2'): io add -> module add -> connect -> disconnect -> io remove, each
%   step first with a failure injected after every write step (state must be unchanged), then
%   for real; module update / simulation / code build; user dictionary entry kept by generate;
%   edit-level rejections.
%   manager_scenario('phase3'): wrapper generation (docs/manager_design.md Phase 3 checks): counter modules
%   in two tasks give the S1 transfer sequences through the Rate Transitions, open enum (no zero
%   member) / vector inputs get their initial values, generate twice leaves every file unchanged,
%   module models and the user dictionary are never written, Model Advisor layout checks pass;
%   rejected: a renamed port, a module at a foreign rate, a missing model, C symbol clashes, dims.
%   manager_scenario('phase4' | 'firmware' | 'board'): the section 1 example with pins
%   (docs/manager_design.md Phase 4 checks): build refuses unassigned interfaces, io list shows free pins,
%   assigning a pin changes only project.json and target/, pin rule rejections, build NoFirmware
%   (target code, no model or dictionary changed); the pin mapping window offers only free pins
%   that fit and the LED by name, gives the same io_map.c as the command line, and puts a refused
%   pin back. 'firmware' (SDK, compiler, kernel): full build
%   with manifest; flash refuses a changed project and a build that failed at link; the same pins
%   build on the bare chip (Board rp2040). 'board': flash,
%   the board answers with the build id, no fault after 5 s.
%   manager_scenario('phase6'): toolkit update (docs/manager_design.md Phase 6 checks) against a clone of
%   the submodule with a revision B (tag v0.0.1) and a revision that breaks generate (tag broken):
%   a dirty submodule / project is refused and left as it is; A -> B builds and every generated
%   file names v0.0.1; the broken update leaves the project on B, unchanged, and still building.
%   manager_scenario('phase7'): the ESP8266 placeholder (docs/manager_design.md Phase 7 checks), with the
%   RP2040 tools hidden: board set pico -> esp8266 keeps the pico pins and reports the ones it
%   cannot carry, generate gives the ESP8266 ProjectERT; io assign / build / flash raise
%   toolkit:notImplemented (the same on hw394, target esp32); back on pico the target code builds;
%   a project board (board new mypcb From rp2040) is checked like a shipped one, gets an on-board
%   LED by editing its file, and is the Hardware board of ProjectERT; toolkit set watchdog_ms and
%   the Toolkit tab of Model Settings (Apply simulated: a refused board leaves every file as it
%   was); toolkit new Board esp8266 (closes this project, last).
%   manager_scenario('bench'): Phase 5 on a wired RP2040 (GP15 -> GP3, GP6, GP7; GP13 -> GP4;
%   GP14 -> GP5): a 2 kHz 25 % PWMO into a CNT and a PWMI, a DO quadrature pattern (400 steps
%   forward, 200 back) into an ENC, the same PWMO into a PWMI limited to 100 Hz (blocks, then
%   faults once its timeout has passed); values read with the diagnostics command 'i'.
root = char(currentProject().RootFolder);
cd(root);
switch phase
    case 'phase2', phase2(root);
    case 'phase3', phase3(root);
    case 'bench',  bench(root);
    case 'phase6', phase6(root);
    case 'phase7', phase7(root);
    otherwise,     phase4(root, phase);
end
fprintf('manager_scenario %s: OK\n', phase);
end

function phase2(root)
p = tk.json_read('project.json');                 % tasks fast 0.01, slow 0.05
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
v = Simulink.Parameter(0.02); v.DataType = 'double';
addEntry(getSection(usr, 'Design Data'), 'Ts_sensor', v);       % a user entry named like ours
saveChanges(usr);

w = {'project.json', 'gen.sldd', 'wrapper', 'target'};   % write steps of every command
step(w, 'io', 'add', 'temp_in', 'AIN');
step(w, 'io', 'add', 'heater_pwm', 'PWMO', 'Freq', '1000');
step([w {'model'}], 'module', 'add', 'temp_scale', 'Task', 'slow', 'In', 'temp_in:mUScal0p1_u16', ...
    'Out', 'temp:TempScal0p01_s16');
step([w {'model'}], 'module', 'add', 'heater_ctrl', 'Task', 'fast', 'In', 'temp:TempScal0p01_s16', ...
    'Out', 'heater_pwm:PctScal0p01_u16, on:boolean');
s0 = state();
toolkit connect auto                              % no answer (stdin closed): nothing saved
d = diff_state(s0, state());
assert(isempty(d), 'connect auto without confirmation changed %s', strjoin(d, ', '));
step(w, 'connect', 'auto', 'Yes', 'true');
p = tk.json_read('project.json');
pairs = cellfun(@(c) [c.producer '>' c.consumer], p.connections, 'UniformOutput', false);
assert(isequal(sort(pairs), sort({'io.temp_in>temp_scale.temp_in', 'temp_scale.temp>heater_ctrl.temp', ...
    'heater_ctrl.heater_pwm>io.heater_pwm'})), 'connect auto: %s', strjoin(pairs, ', '));

% modules: single rate, simulate alone, build with ProjectERT_SIL
for m = {'temp_scale', 0.05; 'heater_ctrl', 0.01}'
    load_system(m{1});
    assert(strcmp(get_param(m{1}, 'DataDictionary'), [p.name '.sldd']));
    cs = getActiveConfigSet(m{1});
    assert(strcmp(cs.SourceName, 'ProjectERT_SIL'));
    set_param(m{1}, 'SimulationCommand', 'update');
    st = Simulink.BlockDiagram.getSampleTimes(m{1});
    d = [st.Value];
    d = d(1:2:end);
    assert(isequal(unique(d(isfinite(d) & d > 0)), m{2}), '%s rates: %s', m{1}, mat2str(d));
    sim(m{1}, 'StopTime', '1');
    close_system(m{1}, 0);
end
slbuild('temp_scale');
assert(isfile(fullfile(root, 'work', 'codegen', 'temp_scale_ert_rtw', 'temp_scale.c')), 'SIL code of temp_scale');

% generate keeps the user's dictionary entry and writes ours
toolkit generate
gen = getSection(Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd'])), 'Design Data');
assert(getValue(getEntry(gen, 'Ts_temp_scale')).Value == 0.05 && getValue(getEntry(gen, 'Ts_heater_ctrl')).Value == 0.01);
assert(~exist(gen, 'Ts_sensor'));
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
assert(getValue(getEntry(getSection(usr, 'Design Data'), 'Ts_sensor')).Value == 0.02, 'Ts_sensor kept');

step(w, 'disconnect', 'temp_scale.temp', 'heater_ctrl.temp');
reject('toolkit:inUse', 'io', 'remove', 'heater_pwm');
step(w, 'io', 'remove', 'heater_pwm', 'Cascade', 'true');
p = tk.json_read('project.json');
assert(isscalar(p.connections) && isscalar(p.interfaces), 'after io remove');

% edit level: accepted / rejected
toolkit io add flow_pulses CNT MaxFreq 1000                % no consumer: fine until build
toolkit io add start_btn DI
toolkit io add status_led DO
reject('toolkit:invalid', 'io', 'add', 'temp_scale', 'DI');               % duplicate global name
reject('toolkit:invalid', 'module', 'add', 'io', 'Task', 'fast');        % reserved name
reject('toolkit:invalid', 'io', 'add', 'x1', 'XYZ');                     % unknown kind
reject('toolkit:invalid', 'io', 'add', 'x2', 'DI', 'Freq', '10');        % setting of another kind
reject('toolkit:invalid', 'connect', 'io.start_btn', 'io.status_led');   % io -> io
reject('toolkit:invalid', 'connect', 'io.temp_in', 'heater_ctrl.temp');  % type mismatch
reject('toolkit:invalid', 'module', 'add', 'm3', 'Task', 'medium');      % unknown task
reject('toolkit:invalid', 'module', 'add', 'm4', 'Task', 'fast', 'In', 'a:double');   % type
end

function phase3(root)
p = tk.json_read('project.json');                 % tasks fast 0.01, slow 0.05
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
ed = Simulink.data.dictionary.EnumTypeDefinition;
appendEnumeral(ed, 'MODE_LOW', 1, '');
appendEnumeral(ed, 'MODE_HIGH', 2, '');
removeEnumeral(ed, 1);
ed.DefaultValue = 'MODE_HIGH';                    % no zero member
addEntry(getSection(usr, 'Design Data'), 'Mode', ed);
saveChanges(usr);

toolkit module add fa Task fast In 'seen:IntScal_u16' Out 'echo:IntScal_u16, cnt:IntScal_u16'
toolkit module add sb Task slow In 'seen:IntScal_u16' Out 'echo:IntScal_u16, cnt:IntScal_u16'
toolkit module add mx Task fast In 'mode:Mode, v:IntScal_u16[3]' Out 'mode_out:Mode, v_out:IntScal_u16[3]'
toolkit connect fa.cnt sb.seen
toolkit connect sb.cnt fa.seen
counter('fa');
counter('sb');
toolkit generate

% generate again: no file changes at all (wrapper, gen.sldd, target, project.json, modules, user dd)
s0 = state();
toolkit generate
d = diff_state(s0, state());
assert(isempty(d), 'second generate changed %s', strjoin(d, ', '));

% simulation: S1 sequences in both directions, initial values on the open inputs
w = [p.name '_wrapper'];
load_system(w);
for b = {'fa', 'sb', 'mx'}
    ph = get_param([w '/' b{1}], 'PortHandles');
    for k = 1:numel(ph.Outport)
        set_param(ph.Outport(k), 'DataLogging', 'on', 'DataLoggingNameMode', 'Custom', ...
            'DataLoggingName', sprintf('%s_%d', b{1}, k));
    end
end
out = sim(w, 'StopTime', '0.3');
close_system(w, 0);
y = @(n) squeeze(out.logsout.get(n).Values.Data);
fast = (1:31)';
slow = (1:7)';
assert(isequal(double(y('fa_2')), fast) && isequal(double(y('sb_2')), slow), 'counters');
assert(isequal(double(y('sb_1')), 1 + 5*(slow - 1)), 'fast -> slow: value of the same release');
assert(isequal(double(y('fa_1')), floor((fast - 1)/5)), 'slow -> fast: one slow period late, 0 first');
m = y('mx_1');
v = y('mx_2');
assert(all(string(m(:)) == "MODE_HIGH") && all(v(:) == 0) && numel(v) == 3*31, ...
    'open input initial values: %s %s, %s %s', class(m), mat2str(size(m)), class(v), mat2str(size(v)));
clear out y m v                                   % enum instances block later dictionary reloads

% Model Advisor layout checks on the generated wrapper
load_system(w);
r = ModelAdvisor.run(w, {'mathworks.jmaab_v6.jc_0903', 'mathworks.jmaab_v6.db_0032', 'mathworks.jmaab.db_0042'}, ...
    'DisplayResults', 'None');
close_system(w, 0);
c = r{1}.CheckResultObjs;
bad = c(~strcmp({c.status}, 'Passed'));
assert(isempty(bad), 'Model Advisor on %s: %s', w, strjoin(strcat({bad.checkID}, ':', {bad.status}), ', '));

% rejections
f = fullfile(root, 'modules', 'mx', 'mx.slx');
reject('toolkit:invalid', 'connect', 'mx.v_out', 'sb.seen');            % [3] -> scalar
load_system(fullfile(root, 'modules', 'sb', 'sb.slx'));
set_param('sb/seen', 'Name', 'seen2');                                  % renamed connected port
save_system('sb');
close_system('sb');
msg = reject('toolkit:invalid', 'generate');
assert(contains(msg, 'sb.seen'), 'renamed port: %s', msg);
load_system(fullfile(root, 'modules', 'sb', 'sb.slx'));
set_param('sb/seen2', 'Name', 'seen');
add_block('lib_signal/PI', 'sb/pi', 'T', 'NumScal0p01_s16', 'Ty', 'NumScal0p01_s16', 'Kp', '0', 'Ki', '1', ...
    'TaskRate', '0.01', 'YMin', '-100', 'YMax', '100', 'Position', [220 400 330 470]);  % left at 10 ms
try, set_param('sb', 'SimulationCommand', 'update'); catch, end         % mask init: ports
add_block('simulink/Sources/Constant', 'sb/pi_e', 'Value', '0', 'OutDataTypeStr', 'NumScal0p01_s16', 'Position', [120 400 150 420]);
add_block('simulink/Sources/Constant', 'sb/pi_r', 'Value', 'false', 'OutDataTypeStr', 'boolean', 'Position', [120 440 150 460]);
add_block('simulink/Sinks/Terminator', 'sb/pi_t', 'Position', [400 420 420 440]);
add_line('sb', 'pi_e/1', 'pi/1');
add_line('sb', 'pi_r/1', 'pi/2');
add_line('sb', 'pi/1', 'pi_t/1');
save_system('sb');
close_system('sb');
msg = reject('toolkit:rate', 'generate');
assert(contains(msg, 'pi'), 'foreign rate: %s', msg);
load_system(fullfile(root, 'modules', 'sb', 'sb.slx'));
delete_line('sb', 'pi_e/1', 'pi/1');
delete_line('sb', 'pi_r/1', 'pi/2');
delete_line('sb', 'pi/1', 'pi_t/1');
cellfun(@(b) delete_block(['sb/' b]), {'pi', 'pi_e', 'pi_r', 'pi_t'});
save_system('sb');
close_system('sb');
movefile(f, [f '.away']);
msg = reject('toolkit:invalid', 'generate');
assert(contains(msg, 'missing'), 'missing model: %s', msg);
movefile([f '.away'], f);
toolkit io add speed PWMI MaxFreq 100 Timeout 1
reject('toolkit:invalid', 'io', 'add', 'speed_freq', 'DI');              % C symbol of speed's port
toolkit generate
end

function phase4(root, level)
p = tk.json_read('project.json');                 % tasks fast 0.01, slow 0.05
toolkit io add temp_in AIN
toolkit io add heater_pwm PWMO Freq 1000
toolkit io add start_btn DI
toolkit io add status_led DO Init true
toolkit module add temp_scale Task slow In 'temp_in:mUScal0p1_u16' Out 'temp:TempScal0p01_s16'
toolkit module add heater_ctrl Task fast In 'temp:TempScal0p01_s16, start_btn:boolean' Out 'heater_pwm:PctScal0p01_u16, status_led:boolean'
toolkit connect auto Yes true
msg = reject('toolkit:build', 'build', 'NoFirmware', 'true');
assert(contains(msg, 'temp_in has no pin') && contains(msg, 'status_led has no pin'), 'unassigned: %s', msg);
t = evalc('toolkit io list');
assert(contains(t, 'free: GP26..GP28') && contains(t, 'free: GP0..GP22, GP26..GP28') && ...
    contains(t, 'on-board led on GP25') && ~contains(t, 'GP25..'), 'io list: %s', t);

% a pin changes only project.json and the target sources
s0 = state();
toolkit io assign temp_in GP26
d = diff_state(s0, state());
tgt = fullfile(root, 'target', 'rp2040');
assert(all(startsWith(d, tgt) | strcmp(d, fullfile(root, 'project.json'))) && any(startsWith(d, tgt)), ...
    'io assign changed %s', strjoin(d, ', '));
reject('toolkit:invalid', 'io', 'assign', 'heater_pwm', 'GP26');         % used by temp_in
msg = reject('toolkit:invalid', 'io', 'assign', 'status_led', 'GP25');   % the on-board LED: by name
assert(contains(msg, 'onboard:led'), 'LED pin: %s', msg);
msg = reject('toolkit:invalid', 'io', 'assign', 'start_btn', 'onboard:led');
assert(contains(msg, 'can be DO / PWMO, not DI'), 'LED as input: %s', msg);
reject('toolkit:invalid', 'io', 'assign', 'start_btn', 'GP2', 'Vref', '3000');   % not a DI setting
toolkit io assign heater_pwm GP15
toolkit io assign start_btn GP2 Pull up Invert true
toolkit io assign status_led GP14

% the pin mapping window (toolkit io window, Model Settings > Toolkit) runs the same commands
f = tk.pin_window(false);
c = onCleanup(@() delete(f));
d = dropdown(f, 'status_led');
assert(strcmp(d.Value, 'GP14') && any(strcmp(d.Items, 'onboard:led')) && any(strcmp(d.Items, 'GP0')) && ...
    ~any(strcmp(d.Items, 'GP2')) && ~any(strcmp(d.Items, 'GP25')), 'status_led choices: %s', strjoin(d.Items, ' '));
d = dropdown(f, 'start_btn');
assert(strcmp(d.Value, 'GP2') && ~any(strcmp(d.Items, 'onboard:led')), 'start_btn choices: %s', strjoin(d.Items, ' '));
pick(f, 'status_led', 'onboard:led');
q = tk.json_read('project.json');
assert(strcmp(q.assign.pico.status_led.onboard, 'led'), 'window: status_led not on the LED');
assert(~any(strcmp(dropdown(f, 'heater_pwm').Items, 'onboard:led')), 'LED still offered to heater_pwm');
w = fileread(fullfile(tgt, 'io_map.c'));
toolkit io unassign status_led
toolkit io assign status_led onboard:led
assert(isequal(w, fileread(fullfile(tgt, 'io_map.c'))), 'window and command line give different io_map.c');
toolkit io assign status_led GP0                  % stale window: it still shows onboard:led
s0 = state();
pick(f, 'status_led', 'onboard:led');
assert(isempty(diff_state(s0, state())) && strcmp(dropdown(f, 'status_led').Value, 'GP0'), ...
    'a stale window undid a command-line change or was not reloaded');
s0 = state();
pick(f, 'heater_pwm', 'GP2');                     % stale window: GP2 went to start_btn meanwhile
assert(isempty(diff_state(s0, state())) && strcmp(dropdown(f, 'heater_pwm').Value, 'GP15'), ...
    'a refused pin changed the project or stayed in the window');
pick(f, 'status_led', '(none)');
assert(strcmp(dropdown(f, 'status_led').Value, '(none)'), 'window: unassign');
pick(f, 'status_led', 'GP14');
q = tk.json_read('project.json');
assert(q.assign.pico.status_led.pin == 14, 'window: status_led back on GP14');
clear c
% M2 kinds, pulled down: the board test runs with nothing on these pins
toolkit io add flow_pulses CNT MaxFreq 1000 Edge falling
toolkit io add motor_enc ENC MaxFreq 4000
toolkit io add speed PWMI MaxFreq 1000 Timeout 0.1
toolkit module add probe Task slow In 'x:IntScal_u32'
msg = reject('toolkit:invalid', 'generate');                            % ports only: nothing to compile
assert(contains(msg, 'probe has no logic yet'), 'virtual module: %s', msg);
toolkit module remove probe
toolkit module add counts Task slow In 'flow_pulses:IntScal_u32, motor_enc:IntScal_s32, speed:PctScal0p01_u16, speed_freq:FreqScal0p1_u32, speed_ok:boolean' Out 'flow_total:IntScal_u32'
toolkit connect auto Yes true
reject('toolkit:invalid', 'io', 'assign', 'motor_enc', 'GP22');             % B would be GP23
toolkit io assign flow_pulses GP3 Pull down
toolkit io assign motor_enc GP4 Pull down Swap true
toolkit io assign speed GP6 Pull down Invert true
c = fileread(fullfile(tgt, 'io_map.c'));
need = {'start_btn = !gpio_get(2);', 'io_pwm_level(heater_pwm, 64516u)', 'gpio_put(14, status_led != 0);', ...
    'flow_pulses = io_cnt_read(&io_ctr[0], 2u);', 'motor_enc = io_enc_read(&io_ctr[1], true);', ...
    '{ pio1, 1, 3, false, 0 },', '{ pio1, 0, 4, true, 0 },', 'gpio_set_pulls(5, false, true);', ...
    '{ uint off = pio_add_program(pio1, &io_enc_program); io_ctr_start(&io_ctr[1], off); }', ...
    'speed_ok = io_pwmi_read(&io_pwmi[0], &d, &f); speed = d; speed_freq = f; }', ...
    '{ "speed", 6, true, 0, 0, { .timeout_us = 100000u, .limit = 4u } },'};
miss = need(~cellfun(@(n) contains(c, n), need));
assert(isempty(miss), 'io_map.c lacks %s:\n%s', strjoin(miss, ' | '), c);

% target code: nothing in the project changes, the SIL config stays in the dictionary
s0 = state();
toolkit build NoFirmware true
d = diff_state(s0, state());
assert(isempty(d), 'build NoFirmware changed %s', strjoin(d, ', '));
src = dir(fullfile(root, 'work', 'codegen_src', '*.c'));
src = {src.name};
assert(all(ismember({'heater_wrapper.c', 'temp_scale.c', 'heater_ctrl.c'}, src)) && ~any(strcmp(src, 'rt_main.c')), ...
    'codegen_src: %s', strjoin(src, ' '));
h = fileread(fullfile(root, 'work', 'codegen_src', 'heater_wrapper.h'));
assert(contains(h, 'heater_wrapper_step0') && contains(h, 'heater_wrapper_step1'), 'step functions');
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
assert(strcmp(get_param(getValue(getEntry(getSection(dd, 'Configurations'), 'ProjectERT_SIL')), 'PortableWordSizes'), 'on'), ...
    'ProjectERT_SIL restored');
if strcmp(level, 'phase4'), return; end

% firmware: link, manifest; flash refuses a changed project and a failed build
man = fullfile(root, 'work', 'fw', [p.name '.manifest.json']);
toolkit build
m = jsondecode(fileread(man));
assert(~isempty(regexp(m.build_id, '^[0-9a-f]{12}(-dirty)?$', 'once')) && isfile(fullfile(root, m.uf2)), 'manifest');
if strcmp(level, 'board')
    toolkit flash
    pause(5);
    l = board_lines('d', 3);
    assert(startsWith(l{1}, 'fault=none'), 'board after 5 s: %s', strjoin(l, ' | '));
    return
end
usr = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '.sldd']));
v = Simulink.Parameter(1);
addEntry(getSection(usr, 'Design Data'), 'k_unused', v);
saveChanges(usr);
reject('toolkit:stale', 'flash');
setenv('TOOLKIT_FAIL_AT', 'link');
reject('toolkit:injected', 'build');
setenv('TOOLKIT_FAIL_AT', '');
assert(~isfile(man), 'a failed build leaves no manifest');
reject('toolkit:noBuild', 'flash');

% bare chip: the same pins on Board rp2040 (SDK board none, generic boot stage 2) build
t = evalc('toolkit board set rp2040');
assert(contains(t, 'pico -> rp2040, 7 of 7 interface(s) with a pin') && ~contains(t, 'lost'), 'board set: %s', t);
toolkit build
c = fileread(fullfile(tgt, 'CMakeLists.txt'));
assert(contains(c, 'set(PICO_BOARD none)') && contains(c, 'set(PICO_DEFAULT_BOOT_STAGE2 boot2_generic_03h)') && ...
    contains(c, 'add_compile_definitions(PICO_FLASH_SIZE_BYTES=2097152)'), ...
    'Board rp2040 CMakeLists:\n%s', c);
assert(isfile(man), 'Board rp2040: manifest');
end

function phase6(root)
id = {'-c', 'user.name=fixture', '-c', 'user.email=fixture@example.invalid'};
git = @(varargin) strtrim(tk.run([{'git'}, varargin]));
sub = fullfile(root, 'toolkit');
toolkit io add status_led DO
toolkit module add blinker Task fast Out 'status_led:boolean'
toolkit module add keeper Task slow Out 'keeper_out:boolean'
toolkit connect auto Yes true
toolkit io assign status_led onboard:led
git('-C', root, 'add', '-A');
git('-C', root, id{:}, 'commit', '-q', '-m', 'phase6 start');
A = git('-C', sub, 'rev-parse', 'HEAD');

% revisions B (v0.0.1) and broken in a clone of the submodule
fx = [tempname '_toolkit'];
cleanup = onCleanup(@() rmdir(fx, 's'));
git('clone', '-q', sub, fx);
git('-C', fx, id{:}, 'commit', '-q', '--allow-empty', '-m', 'B');
git('-C', fx, 'tag', 'v0.0.1');
B = git('-C', fx, 'rev-parse', 'HEAD');
f = fullfile(fx, 'manager', '+tk', 'write_generated.m');
tk.write_text(f, strrep(fileread(f), 'ver = tk.version();', ...
    'error(''toolkit:broken'', ''broken revision''); ver = tk.version();'));
git('-C', fx, id{:}, 'commit', '-q', '-a', '-m', 'broken');
git('-C', fx, 'tag', 'broken');

% refused, and left as it is
stray = fullfile(sub, 'stray.txt');
tk.write_text(stray, 'x');
msg = reject('toolkit:dirty', 'update', 'Source', fx);
assert(contains(msg, 'submodule') && isfile(stray), 'dirty submodule: %s', msg);
delete(stray);
tk.write_text(fullfile(root, 'README.md'), [fileread(fullfile(root, 'README.md')) 'x']);
reject('toolkit:dirty', 'update', 'Source', fx);
git('-C', root, 'checkout', '-q', 'README.md');
assert(strcmp(git('-C', sub, 'rev-parse', 'HEAD'), A), 'refused update moved the submodule');

% A -> B (default Ref: the newest release tag)
toolkit('update', 'Source', fx, 'NoFirmware', 'true');
p = tk.json_read(fullfile(root, 'project.json'));
assert(strcmp(p.toolkit.ref, 'v0.0.1') && strcmp(p.toolkit.commit, B) && ...
    strcmp(git('-C', sub, 'rev-parse', 'HEAD'), B), 'after update: %s %s', p.toolkit.ref, p.toolkit.commit);
markers(root, 'v0.0.1', 'v0.0.0');
assert(~isempty(git('-C', root, 'diff', '--cached', '--name-only')), 'update staged nothing');
git('-C', root, id{:}, 'commit', '-q', '-m', 'toolkit v0.0.1');
t = evalc('toolkit(''update'', ''Ref'', ''v0.0.1'', ''Source'', fx)');
assert(contains(t, 'already uses'), 'same revision: %s', t);

% a revision that breaks generate: back on B, nothing changed, still building
msg = reject('toolkit:update', 'update', 'Ref', 'broken', 'Source', fx, 'NoFirmware', 'true');
assert(contains(msg, 'broken revision') && contains(msg, 'back on v0.0.1'), 'broken update: %s', msg);
assert(strcmp(git('-C', sub, 'rev-parse', 'HEAD'), B), 'submodule not back on B');
assert(isempty(git('-C', root, 'status', '--porcelain')), 'project changed: %s', git('-C', root, 'status', '--porcelain'));
markers(root, 'v0.0.1', 'v0.0.0');
toolkit build NoFirmware true
end

function phase7(root)
for v = {'PICO_SDK_PATH', 'FREERTOS_KERNEL_PATH', 'RP2040_GCC_BIN'}
    setenv(v{1}, fullfile(tempdir, 'no_rp2040_tools'));
end
toolkit io add status_led DO
toolkit io add temp_in AIN
toolkit module add blinker Task fast In 'temp_in:mUScal0p1_u16' Out 'status_led:boolean'
toolkit module add keeper Task slow Out 'keeper_out:boolean'
toolkit connect auto Yes true
toolkit io assign status_led onboard:led
toolkit io assign temp_in GP26
t = evalc('toolkit board set esp8266');
assert(contains(t, 'pico -> esp8266, 0 of 2') && contains(t, 'status_led lost its pin: ESP8266 target'), 'board set: %s', t);
assert(isfile(fullfile(root, 'target', 'esp8266', 'README.md')), 'no target/esp8266/README.md');
device(root, 'Generic->32-bit Embedded Processor', 'GradualUnderflow');
t = evalc('toolkit io list');
assert(contains(t, 'pin (esp8266)') && contains(t, 'status_led'), 'io list: %s', t);
for c = {{'io', 'assign', 'status_led', 'GP2'}, {'build'}, {'build', 'NoFirmware', 'true'}, {'flash'}}
    msg = reject('toolkit:notImplemented', c{1}{:});
    assert(contains(msg, 'models and wrapper are ready'), '%s: %s', strjoin(c{1}, ' '), msg);
end
toolkit board set hw394                           % ESP32 placeholder: same path, own target folder
assert(isfile(fullfile(root, 'target', 'esp32', 'README.md')), 'no target/esp32/README.md');
device(root, 'Generic->32-bit Embedded Processor', 'GradualUnderflow');
for c = {{'io', 'assign', 'status_led', '2'}, {'build', 'NoFirmware', 'true'}}
    msg = reject('toolkit:notImplemented', c{1}{:});
    assert(contains(msg, 'ESP32 target'), '%s: %s', strjoin(c{1}, ' '), msg);
end
p = tk.json_read('project.json');
assert(strcmp(p.assign.pico.status_led.onboard, 'led') && p.assign.pico.temp_in.pin == 26 && ...
    isequal(fieldnames(p.assign), {'pico'}), 'assign after board set: %s', jsonencode(p.assign));
t = evalc('toolkit board set pico');
assert(contains(t, 'hw394 -> pico, 2 of 2'), 'board set back: %s', t);
device(root, 'ARM Compatible->ARM Cortex-M', 'FlushToZero');
toolkit build NoFirmware true AllowUnwired true
msg = reject('toolkit:missingTool', 'build');
assert(contains(msg, 'no_rp2040_tools'), 'build without tools: %s', msg);

% toolkit set and Model Settings > Code Generation > Toolkit (Apply simulated: the dialog writes the
% value into ProjectERT_SIL, an entry of heater_gen.sldd, then runs the PostApplyCallback)
t = evalc('toolkit set watchdog_ms 1000');
assert(contains(t, 'watchdog_ms = 1000'), 'set: %s', t);
assert(contains(fileread(fullfile(root, 'target', 'rp2040', 'main.c')), 'WATCHDOG_MS     1000u'), 'main.c: no 1000 ms watchdog');
tab(root, 'pico', 1000);
s0 = state();
reject('toolkit:invalid', 'set', 'watchdog_ms', '5');
reject('toolkit:invalid', 'set', 'watchdog_ms', 'abc');
msg = reject('toolkit:usage', 'set', 'tick_hz', '500');
assert(contains(msg, 'known: watchdog_ms'), 'set tick_hz: %s', msg);
assert(isempty(diff_state(s0, state())), 'refused set changed files');
apply(root, 'TkWatchdogMs', 2000, '');
tab(root, 'pico', 2000);
s0 = state();
apply(root, 'TkBoard', 'nosuch', 'unknown board "nosuch"');
d = diff_state(s0, state());
assert(isempty(d), 'refused Apply changed %s', strjoin(d, ', '));
tab(root, 'pico', 2000);                          % the dialog's edit is gone: project.json again
apply(root, 'TkBoard', 'rp2040', '');
tab(root, 'rp2040', 2000);
t = evalc('toolkit board set pico');
assert(contains(t, 'rp2040 -> pico, 2 of 2'), 'board set back from rp2040: %s', t);

% a project board (custom PCB): copied from rp2040, checked like a shipped one, in Model Settings
reject('toolkit:invalid', 'board', 'new', 'pico', 'From', 'rp2040');
reject('toolkit:usage', 'board', 'new', 'mypcb');
toolkit board new mypcb From rp2040
f = fullfile(root, 'target', 'boards', 'mypcb.json');
t = evalc('toolkit board set mypcb');
assert(contains(t, 'pico -> mypcb, 1 of 2') && contains(t, 'status_led lost its pin') && ...
    contains(t, 'has no on-board "led"'), 'board set mypcb: %s', t);
device(root, 'ARM Compatible->ARM Cortex-M', 'FlushToZero');     % Hardware board 'mypcb (project heater)'
s = jsondecode(fileread(f));
s.resources = struct('led', struct('pins', 25, 'kinds', {{'DO'}}, 'note', 'red LED to GND'));
tk.write_text(f, jsonencode(s, 'PrettyPrint', true));
msg = reject('toolkit:invalid', 'io', 'list');
assert(contains(msg, 'target/boards/mypcb.json') && contains(msg, 'already in gpio'), 'bad project board: %s', msg);
s.gpio = setdiff(s.gpio, 25);
tk.write_text(f, jsonencode(s, 'PrettyPrint', true));
toolkit io assign status_led onboard:led
msg = reject('toolkit:invalid', 'io', 'assign', 'status_led', 'GP25');
assert(contains(msg, 'on-board led of board mypcb'), 'reserved pin: %s', msg);
t = evalc('toolkit io list');
assert(contains(t, 'onboard:led (GP25)') && contains(t, 'red LED to GND'), 'io list mypcb: %s', t);

% a new project for the board (closes this one): the toolkit submodule is the source (v0.0.0)
dst = [tempname '_esp'];
cleanup = onCleanup(@() rmdir(dst, 's'));
args = {'new', fullfile(dst, 'pump'), 'Board', 'esp8266', 'Source', fullfile(root, 'toolkit')};
msg = reject('toolkit:projectOpen', args{:});
assert(contains(msg, 'close(currentProject)') && ~isfolder(dst), 'new in a project: %s', msg);
close(currentProject);
addpath(fullfile(root, 'toolkit', 'manager'));
toolkit(args{:});
q = tk.json_read(fullfile(dst, 'pump', 'project.json'));
assert(strcmp(q.board, 'esp8266'), 'new: board %s', q.board);
assert(isfile(fullfile(dst, 'pump', 'target', 'esp8266', 'README.md')), 'new: no target/esp8266');
end

function device(root, dev, den)
p = tk.json_read(fullfile(root, 'project.json'));
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
cs = getValue(getEntry(getSection(dd, 'Configurations'), 'ProjectERT'));
close(dd);
got = {get_param(cs, 'ProdHWDeviceType'), get_param(cs, 'DenormalBehavior'), get_param(cs, 'ProdEndianess'), ...
    get_param(cs, 'HardwareBoard'), get_param(cs, 'SystemTargetFile')};
want = {dev, den, 'LittleEndian', tk.boards(p.board).title, 'toolkit_ert.tlc'};
assert(isequal(got, want), 'ProjectERT: %s', strjoin(got, ', '));
end

function d = dropdown(f, name)
% the pin list of interface NAME in the pin mapping window F
d = findall(f, 'Type', 'uidropdown', 'Tag', name);
assert(isscalar(d), 'pin window: no row %s', name);
end

function pick(f, name, v)
% choose V in NAME's pin list (a value not in the list: the window is older than the project)
d = dropdown(f, name);
e = struct('Value', v, 'PreviousValue', d.Value);
if any(strcmp(d.Items, v)), d.Value = v; end
d.ValueChangedFcn(d, e);
end

function tab(root, board, wd)
% project.json and both configurations' Toolkit tab (toolkit_ert.tlc): BOARD, watchdog WD ms
p = tk.json_read(fullfile(root, 'project.json'));
assert(strcmp(p.board, board) && p.watchdog_ms == wd, 'project.json: %s, %d ms', p.board, p.watchdog_ms);
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
for n = {'ProjectERT_SIL', 'ProjectERT'}
    cs = getValue(getEntry(getSection(dd, 'Configurations'), n{1}));
    got = {get_param(cs, 'SystemTargetFile'), get_param(cs, 'TkBoard'), double(get_param(cs, 'TkWatchdogMs'))};
    assert(isequal(got, {'toolkit_ert.tlc', board, wd}), '%s Toolkit tab: %s %s %d', n{1}, got{:});
end
close(dd);
end

function apply(root, key, v, err)
% Model Settings > Toolkit: the dialog sets KEY = V in ProjectERT_SIL (heater_gen.sldd now unsaved),
% then Apply runs the PostApplyCallback; ERR: the expected refusal ('' = accepted)
p = tk.json_read(fullfile(root, 'project.json'));
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
e = getEntry(getSection(dd, 'Configurations'), 'ProjectERT_SIL');
cs = getValue(e);
set_param(cs, key, v);
setValue(e, cs);
assert(dd.HasUnsavedChanges, 'dialog edit: %s_gen.sldd not changed', p.name);
try
    tk.stf_apply([], getComponent(getComponent(cs, 'Code Generation'), 'Target'), true);
    assert(isempty(err), 'Apply %s = %s accepted', key, num2str(v));
catch me
    if isempty(err) || ~contains(me.message, err), rethrow(me); end
end
assert(~dd.HasUnsavedChanges, 'Apply left %s_gen.sldd unsaved', p.name);
end

function markers(root, want, gone)
% every generated text file and both configurations name toolkit WANT, none GONE
f = dir(fullfile(root, 'target', '**', '*'));
f = f(~[f.isdir]);
for k = 1:numel(f)
    t = fileread(fullfile(f(k).folder, f(k).name));
    assert(contains(t, ['(toolkit ' want ')']) && ~contains(t, ['toolkit ' gone]), '%s: marker', f(k).name);
end
p = tk.json_read(fullfile(root, 'project.json'));
dd = Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd']));
cs = getSection(dd, 'Configurations');
for c = {'ProjectERT', 'ProjectERT_SIL'}
    d = get_param(getValue(getEntry(cs, c{1})), 'Description');
    assert(contains(d, ['(toolkit ' want ')']), '%s: %s', c{1}, d);
end
close(dd);
end

function bench(root)
toolkit io add bench_pwm PWMO Freq 2000
toolkit io add quad_a DO
toolkit io add quad_b DO
toolkit io add bench_cnt CNT MaxFreq 2000
toolkit io add bench_enc ENC MaxFreq 1000
toolkit io add bench_pwmi PWMI MaxFreq 2000 Timeout 0.1
toolkit io add bench_noisy PWMI MaxFreq 100 Timeout 20
toolkit module add bench_src Task fast Out 'bench_pwm:PctScal0p01_u16, quad_a:boolean, quad_b:boolean'
toolkit module add bench_in Task slow In 'bench_cnt:IntScal_u32, bench_enc:IntScal_s32, bench_pwmi:PctScal0p01_u16, bench_pwmi_freq:FreqScal0p1_u32, bench_pwmi_ok:boolean, bench_noisy:PctScal0p01_u16, bench_noisy_freq:FreqScal0p1_u32, bench_noisy_ok:boolean' Out 'bench_total:IntScal_u32'
quad_source(root, 'bench_src');
toolkit connect auto Yes true
toolkit io assign bench_pwm GP15
toolkit io assign quad_a GP13
toolkit io assign quad_b GP14
toolkit io assign bench_cnt GP3 Pull down
toolkit io assign bench_enc GP4 Pull down
toolkit io assign bench_pwmi GP6 Pull down
toolkit io assign bench_noisy GP7 Pull down
toolkit build
toolkit flash
pause(8);                                          % quadrature pattern ends 6 s after t0
li = board_lines('i', 1);
v = io_values(li);
d = board_lines('d', 3);
fprintf('%s\n', li{1}, d{:});
t = number(d{1}, 't_us') / 1e6;
assert(startsWith(d{1}, 'fault=none') && t > 6.5 && t < 19, 'before the noisy fault: %s', d{1});
n = v('bench_cnt.reads');
assert(abs(v('bench_cnt') - 100) <= 1, 'CNT delta per 50 ms at 2 kHz: %d', v('bench_cnt'));
assert(abs(v('bench_cnt.total') - 100 * (n - 1)) <= 2, 'CNT total %d after %d reads (first delta 0)', v('bench_cnt.total'), n);
assert(v('bench_enc.total') == 200, 'ENC total %d (400 forward, 200 back)', v('bench_enc.total'));
assert(v('bench_enc') == 0, 'ENC delta after the pattern: %d', v('bench_enc'));
assert(v('bench_pwmi_ok') == 1 && abs(v('bench_pwmi') - 2500) <= 50 && abs(v('bench_pwmi_freq') - 20000) <= 40, ...
    'PWMI 25 %% / 2 kHz: duty %d freq %d ok %d', v('bench_pwmi'), v('bench_pwmi_freq'), v('bench_pwmi_ok'));
assert(v('bench_noisy_ok') == 0 && v('bench_noisy_freq') == 0, 'noisy PWMI blocked');
pause(max(0, 23 - t));                             % fault once 20 s over the limit (next retry)
d = board_lines('d', 3);
fprintf('%s\n', d{:});
at = number(d{1}, 'at_us') / 1e6;
assert(startsWith(d{1}, 'fault=PWMI over limit task=bench_noisy') && at >= 20 && at < 20.5, 'noisy fault: %s', d{1});
end

function quad_source(root, m)
% bench_src: PWMO at 25 %, quad_a / quad_b step a quadrature pattern every run (A leads B):
% 400 steps forward, 200 back, then hold
load_system(fullfile(root, 'modules', m, [m '.slx']));
set_param([m '/bench_pwm_src'], 'Value', '25');
for q = {'quad_a', 'quad_b'}
    delete_line(m, [q{1} '_src/1'], [q{1} '/1']);
    delete_block([m '/' q{1} '_src']);
end
add_block('simulink/Sources/Constant', [m '/one'], 'Value', '1', 'OutDataTypeStr', 'uint16', ...
    'SampleTime', ['Ts_' m], 'Position', [100 300 130 320]);
add_block('simulink/Math Operations/Sum', [m '/k_add'], 'Inputs', '++', 'IconShape', 'rectangular', ...
    'OutDataTypeStr', 'uint16', 'Position', [180 290 210 340]);
add_block('simulink/Discrete/Unit Delay', [m '/k'], 'InitialCondition', '0', 'SampleTime', ['Ts_' m], ...
    'Position', [250 300 280 330]);
add_block('simulink/User-Defined Functions/MATLAB Function', [m '/quad'], 'Position', [330 290 400 340]);
ch = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [m '/quad']);
ch.Script = sprintf(['function [a, b] = quad(k)\n' ...
    'if k < uint16(400)\n    p = bitand(k, uint16(3));\n' ...
    'elseif k < uint16(600)\n    p = bitand(uint16(800) - k, uint16(3));\n' ...
    'else\n    p = uint16(0);\nend\n' ...
    'a = p == uint16(1) || p == uint16(2);\nb = p >= uint16(2);\n']);
for o = {'a', 'b'}
    dd = ch.find('-isa', 'Stateflow.Data', 'Name', o{1});
    dd.DataType = 'boolean';
end
add_line(m, 'one/1', 'k_add/1');
add_line(m, 'k/1', 'k_add/2');
add_line(m, 'k_add/1', 'k/1');
add_line(m, 'k/1', 'quad/1');
add_line(m, 'quad/1', 'quad_a/1');
add_line(m, 'quad/2', 'quad_b/1');
save_system(m);
close_system(m);
end

function x = number(l, key)
% value of key=<digits> in a diagnostics line
t = regexp(l, ['(?<![\w.])' key '=(\d+)'], 'tokens', 'once');
assert(~isempty(t), 'no %s in: %s', key, l);
x = str2double(t{1});
end

function v = io_values(l)
% the 'i' line "io a=1 b.total=2 ..." -> map name -> number
v = containers.Map();
for t = regexp(l{1}, '(\S+)=(-?\d+)', 'tokens')   % keys are whole tokens
    v(t{1}{1}) = str2double(t{1}{2});
end
end

function l = board_lines(cmd, n)
% send CMD to the board's diagnostics, read N lines
port = strtok(strtrim(tk.run({rp2040pil.paths().Flash, '--find'})));
s = serialport(port, 115200, 'Timeout', 2);
flush(s);
write(s, cmd, 'char');
l = cell(1, n);
for k = 1:n, l{k} = strtrim(char(readline(s))); end
clear s
end

function counter(m)
% replace the boilerplate Constant of output cnt by a step counter 1, 2, 3 ...
load_system(m);
delete_line(m, 'cnt_src/1', 'cnt/1');
delete_block([m '/cnt_src']);
add_block('simulink/Sources/Constant', [m '/one'], 'Value', '1', 'OutDataTypeStr', 'IntScal_u16', ...
    'SampleTime', ['Ts_' m], 'Position', [300 300 330 320]);
add_block('simulink/Math Operations/Sum', [m '/cnt_add'], 'Inputs', '++', 'IconShape', 'rectangular', ...
    'OutDataTypeStr', 'IntScal_u16', 'AccumDataTypeStr', 'IntScal_u32', 'Position', [380 290 410 340]);
add_block('simulink/Discrete/Unit Delay', [m '/cnt_z'], 'InitialCondition', '0', 'SampleTime', ['Ts_' m], ...
    'Position', [380 360 410 390], 'Orientation', 'left');
add_line(m, 'one/1', 'cnt_add/1');
add_line(m, 'cnt_z/1', 'cnt_add/2');
add_line(m, 'cnt_add/1', 'cnt_z/1');
add_line(m, 'cnt_add/1', 'cnt/1');
save_system(m);
close_system(m);
end

function step(tags, varargin)
% the command fails after each write step TAG with the state unchanged, then succeeds
for t = tags
    s0 = state();
    msg = '';
    setenv('TOOLKIT_FAIL_AT', t{1});
    try
        toolkit(varargin{:});
        ok = false;
    catch me
        ok = strcmp(me.identifier, 'toolkit:injected');
        msg = me.message;
    end
    setenv('TOOLKIT_FAIL_AT', '');
    assert(ok, 'toolkit %s: no injected failure after %s (%s)', strjoin(varargin, ' '), t{1}, msg);
    d = diff_state(s0, state());
    assert(isempty(d), 'toolkit %s, failure after %s: changed %s', strjoin(varargin, ' '), t{1}, strjoin(d, ', '));
end
toolkit(varargin{:});
end

function msg = reject(id, varargin)
try
    toolkit(varargin{:});
    error('scenario:accepted', 'toolkit %s was accepted', strjoin(varargin, ' '));
catch me
    assert(strcmp(me.identifier, id), 'toolkit %s: %s (%s)', strjoin(varargin, ' '), me.identifier, me.message);
    msg = me.message;
end
end

function s = state()
% every project file (not .git, toolkit, work) with its bytes
d = dir(fullfile(pwd, '**', '*'));
d = d(~[d.isdir]);
f = fullfile({d.folder}, {d.name});
f = f(~startsWith(f, fullfile(pwd, {'.git', 'toolkit', 'work'})));
s = containers.Map();
for k = 1:numel(f)
    fid = fopen(f{k}, 'r');
    s(f{k}) = fread(fid, Inf, '*uint8')';
    fclose(fid);
end
end

function d = diff_state(a, b)
k = union(keys(a), keys(b));
d = k(cellfun(@(x) ~isKey(a, x) || ~isKey(b, x) || ~isequal(a(x), b(x)), k));
end
