function tests = toolkit_checks_test
%TOOLKIT_CHECKS_TEST Checks that are not signal baselines (runtests('tests/toolkit_checks_test.m')):
%   - masks reject invalid configurations with a specific error identifier
%   - library block attributes (square Sum, same input types, saturation, rounding)
%   - the DataTypes model has one output per dictionary enum; enums match sldd/enums_manifest.csv
%   - overflow / saturation diagnostics of every test model and its harnesses, strict ToolkitERT
%   - project membership = git-tracked files, project integrity checks
%   - generated code of the integer libraries: no float / libm / 64-bit / signed-shift helpers
tests = functiontests(localfunctions);
end

function setupOnce(tc)
tc.TestData.root = char(currentProject().RootFolder);
load_system('toolkit_test');                                % enums / dictionaries resolvable
end

% ------------------------------------------------------------------ mask rejection
function testLnInputStep(tc)
for v = {'0', '-1e-4', 'Inf', 'NaN'}
    expect_mask_error(tc, 'lib_math/Ln', {'InputStep', v{1}}, 'lib_math:InputStep');
end
end

function testLookupRepeatedBreakpoint(tc)
expect_mask_error(tc, 'lib_signal/Lookup1D', {'T','IntScal_u16','Ty','IntScal_s16','BP','[0 100 100]','TB','[1 2 3]'}, ...
    'lib_signal:param', 'strictly increasing');
end

function testSignalWordLength(tc)
expect_mask_error(tc, 'lib_signal/LowPassPT1', {'T','IntScal_u32'}, 'lib_signal:param', '8- or 16-bit');
end

function testQualifierTimes(tc)   % Timeout must be > 0; Timeout + Hold must fit the uint16 age
expect_mask_error(tc, 'lib_signal/SignalQualifier', {'T','NumScal0p01_s16','Timeout','0'}, 'lib_signal:param', 'Timeout must be');
expect_mask_error(tc, 'lib_signal/SignalQualifier', {'T','NumScal0p01_s16','Timeout','600','Hold','60'}, 'lib_signal:param', '65534');
end

function testSignalTimeQuantisation(tc)
% PT1: Tau = 1.5 TaskRate rounds to 2 steps (33 % off); GradientCheck: 0.5 / s at 0.01 s is
% 0.005 LSB per step, rounds to 0 (every change a fault). MaxRate = 0 stays allowed.
expect_mask_error(tc, 'lib_signal/LowPassPT1', {'T','IntScal_u16','Tau','0.015'}, 'lib_signal:param', 'more than 5 %');
expect_mask_error(tc, 'lib_signal/GradientCheck', {'T','IntScal_u16','MaxRate','0.5'}, 'lib_signal:param', 'below one step');
end

function testSignalGainUnrepresentable(tc)   % Ki*TaskRate = 3.3e-6: below 1/16384, no n/d within 1e-4
expect_mask_error(tc, 'lib_signal/PI', {'T','NumScal0p01_s16','Ty','NumScal0p01_s16','Kp','0','Ki','3.3333e-4'}, ...
    'lib_signal:param', 'cannot be represented');
end

function testCanFieldPastFrame(tc)
expect_mask_error(tc, 'lib_can/CanSignalUnpack', {'FrameBytes','8','StartBit','60','Length','12'}, 'lib_field:Range');
expect_mask_error(tc, 'lib_can/CanSignalPack', {'FrameBytes','64','StartBit','505','Length','8','ByteOrder','Motorola'}, 'lib_field:Range');
end

function testTimerPresetRoundsPastMax(tc)    % 655.35 s at 0.02 s rounds up to 655.36 s > u16 max
expect_mask_error(tc, 'lib_timers/TON', {'PT','655.35','TaskRate','0.02','WordLength','16'}, 'lib_timers:PTRange');
end

% ------------------------------------------------------------------ enums
function testEnumOutputsMatchDictionary(tc)
[names, lits] = dict_enums();
load_system(fullfile(tc.TestData.root, 'tests', 'toolkit_types_test.slx'));
o = find_system('toolkit_types_test', 'SearchDepth', 1, 'RegExp', 'on', 'BlockType', 'Outport', 'Name', '^enum_');
got = sort(string(get_param(o, 'Name')));
want = sort("enum_" + names(:) + "_" + cellfun(@(c) c(end), lits(:)));
tc.verifyEqual(got, want, 'toolkit_types_test is stale: run build_lib_can, then build_types_test.');
end

function testEnumManifest(tc)
m = readtable(fullfile(tc.TestData.root, 'sldd', 'enums_manifest.csv'), 'TextType', 'string');
[names, lits, vals, st] = dict_enums();
rows = table(strings(0,1), strings(0,1), zeros(0,1), strings(0,1), 'VariableNames', m.Properties.VariableNames);
for k = 1:numel(names)
    n = numel(lits{k});
    rows = [rows; table(repmat(names(k), n, 1), lits{k}(:), vals{k}(:), repmat(st(k), n, 1), ...
        'VariableNames', m.Properties.VariableNames)]; %#ok<AGROW>
end
tc.verifyEqual(sortrows(rows), sortrows(m), ...
    'enums.sldd differs from sldd/enums_manifest.csv (exported C interface): version the change in both.');
end

% ------------------------------------------------------------------ library block attributes
function testLibraryAttributes(tc)
% CLAUDE.md block rules, all libraries: square Sum, same input types on Logical / Relational
% Operator, Switch on a boolean (u2 ~= 0). lib_logic / lib_signal only (the others rely on
% wrap-around): saturate on integer overflow, rounding Simplest.
o = {'LookUnderMasks','all','FollowLinks','on'};
rule = {'Sum','IconShape','rectangular'; 'Logic','AllPortsSameDT','on'; ...
        'RelationalOperator','InputSameDT','on'; 'Switch','Criteria','u2 ~= 0'};
for L = ["lib_logic" "lib_signal" "lib_math" "lib_bits" "lib_can" "lib_timers"]
    load_system(L);
    for k = 1:size(rule, 1)
        b = find_system(L, o{:}, 'BlockType', rule{k,1});
        tc.verifyEmpty(b(~strcmp(get_param(b, rule{k,2}), rule{k,3})), sprintf('%s ~= %s', rule{k,2}, rule{k,3}));
    end
    if ismember(L, ["lib_logic" "lib_signal"])
        b = find_system(L, o{:}, 'Type', 'block');
        b = b(~strcmp(get_param(b, 'BlockType'), 'SubSystem'));
        for p = ["SaturateOnIntegerOverflow" "on"; "RndMeth" "Simplest"]'
            h = b(cellfun(@(x) isfield(get_param(x, 'ObjectParameters'), p(1)), b));
            tc.verifyEmpty(h(~strcmp(get_param(h, p(1)), p(2))), p(1) + " ~= " + p(2));
        end
    end
end
end

% ------------------------------------------------------------------ configurations
function testDiagnostics(tc)
% model -> {IntegerOverflowMsg, IntegerSaturationMsg} (README "Code generation settings")
want = {'toolkit_test', {'warning','warning'}; 'toolkit_types_test', {'warning','none'}};
for m = ["lib_test" "timers_test" "bits_test" "math_test" "signal_test"], want(end+1,:) = {char(m), {'error','error'}}; end %#ok<AGROW>
for k = 1:size(want, 1)
    mdl = want{k,1}; load_system(fullfile(tc.TestData.root, 'tests', [mdl '.slx']));
    tc.verifyEqual(diag_of(mdl), want{k,2}, [mdl ': active configuration']);
    h = sltest.harness.find(mdl);
    for j = 1:numel(h)
        sltest.harness.load(mdl, h(j).name);
        tc.verifyEqual(diag_of(h(j).name), want{k,2}, [h(j).name ': harness copy of the configuration']);
        close_system(h(j).name, 0);
    end
end
end

function testStrictConsumerConfig(tc)
dd = Simulink.data.dictionary.open('toolkit.sldd'); c = onCleanup(@() close(dd));
cs = getValue(getEntry(getSection(dd, 'Configurations'), 'ToolkitERT'));
tc.verifyEqual({get_param(cs, 'IntegerOverflowMsg'), get_param(cs, 'IntegerSaturationMsg')}, {'error','error'});
ref = getActiveConfigSet('toolkit_test');                   % same settings as the reference otherwise
for p = ["SystemTargetFile" "ProdHWDeviceType" "FixedStep" "SolverMode" "PortableWordSizes"]
    tc.verifyEqual(get_param(cs, p), get_param(ref, p), "ToolkitERT." + p);
end
end

% ------------------------------------------------------------------ project
function testProjectMembership(tc)
p = currentProject; r = string(tc.TestData.root);
pf = string({p.Files.Path}'); pf = pf(~isfolder(pf));
[~, g] = system(sprintf('git -C "%s" ls-files', r)); g = r + "/" + splitlines(strtrim(string(g)));
skip = @(x) x(~startsWith(x, r + "/resources/project") & ~endsWith(x, [".gitignore" ".gitattributes" "toolkit.prj"]));
g = skip(g); pf = skip(pf);
tc.verifyEmpty(setdiff(pf, g), 'project files that are not in git');
tc.verifyEmpty(setdiff(g, pf), 'git files that are not in the project');
c = runChecks(p); tc.verifyTrue(all([c.Passed]), strjoin(string({c(~[c.Passed]).Description}), newline));
end

% ------------------------------------------------------------------ generated code
function testIntegerCode(tc)
% lib_math (no libm / float), lib_bits + lib_can and lib_signal: integer-only C under the
% MISRA configuration. Comments and strings are stripped before matching (symbols only).
bad = ["\<(float|double|real_T|real32_T|real64_T|creal_T)\>", "\<u?int64_T\>", "\<long\s+long\>", ...
       "#\s*include\s*<math\.h>", "\<asr_s\d+", ...
       "\<(sin|cos|tan|asin|acos|atan|atan2|sqrt|exp|exp2|log|log2|log10|pow|floor|ceil|fabs|fmod|round)f?\s*\("];
for mdl = ["math_test" "bits_test" "signal_test" "timers_test" "lib_test"]
    load_system(fullfile(tc.TestData.root, 'tests', mdl + ".slx"));
    evalc('slbuild(mdl)');
    cg = Simulink.fileGenControl('get', 'CodeGenFolder');
    files = code_files(fullfile(cg, mdl + "_ert_rtw"), fullfile(cg, 'slprj', 'ert', '_sharedutils'));
    for f = files'
        txt = regexprep(fileread(f), {'/\*.*?\*/', '//[^\n]*', '"(\\.|[^"\\])*"'}, '');
        for b = bad
            hit = regexp(txt, b, 'match', 'once');
            tc.verifyEmpty(hit, sprintf('%s: %s matches %s', mdl, f, b));
        end
    end
end
end

% ------------------------------------------------------------------ consumer example
function testConsumerExample(tc)
% examples/temp_control: links only toolkit.sldd, strict ToolkitERT by reference; MIL and SIL
% outputs equal the saved expected outputs (examples/build_temp_control.m oracle) at every step
mdl = 'temp_control'; ed = fullfile(tc.TestData.root, 'examples');
load_system(fullfile(ed, [mdl '.slx'])); S = load(fullfile(ed, 'temp_control_io.mat'));
tc.verifyEqual(get_param(mdl, 'DataDictionary'), 'toolkit.sldd');
tc.verifyClass(getActiveConfigSet(mdl), 'Simulink.ConfigSetRef');
for mode = ["normal", "software-in-the-loop (sil)"]
    in = Simulink.SimulationInput(mdl).setExternalInput(S.ds).setModelParameter('StopTime', num2str(S.stop), ...
        'SimulationMode', mode);
    evalc('o = sim(in);');
    for n = ["heater", "temp_q", "temp_used"]
        v = o.yout.getElement(n).Values.Data; if isfi(v), v = double(v.int); else, v = double(v); end
        tc.verifyEqual(v(:), S.ex.(n)(:), sprintf('%s (%s) differs from the expected output', n, mode));
    end
end
end

% ------------------------------------------------------------------ coverage
function testTimerCoverage(tc)
% decision / condition / MC/DC of the 38 TimerChart instances on the timers_test input
% (Simulink Coverage). Floors = docs/requirements.md; raise them when coverage improves.
mdl = 'timers_test'; load_system(fullfile(tc.TestData.root, 'tests', [mdl '.slx']));
S = load(fullfile(tc.TestData.root, 'tests', 'timers_test_input.mat'));
in = Simulink.SimulationInput(mdl); in = in.setExternalInput(S.ds);
in = in.setModelParameter('CovEnable', 'on', 'CovMetricStructuralLevel', 'MCDC', 'CovHighlightResults', 'off', ...
    'CovHtmlReporting', 'off', 'CovSaveSingleToWorkspaceVar', 'on', 'CovSaveName', 'covd', 'CovEnableCumulative', 'off');
o = sim(in); cd_ = o.covd;
b = find_system(mdl, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'Name', 'TimerChart');
z = @(x) [x zeros(1, 2 - numel(x))]; R = zeros(numel(b), 6);
for k = 1:numel(b), R(k,:) = [z(decisioninfo(cd_, b{k})) z(conditioninfo(cd_, b{k})) z(mcdcinfo(cd_, b{k}))]; end
s = sum(R, 1);
fprintf('TimerChart coverage: decision %d/%d, condition %d/%d, MC/DC %d/%d\n', s);
tc.verifyGreaterThanOrEqual(s([1 3 5]), [793 248 46], 'timer chart coverage fell below the recorded floor');
end

% ================================================================== helpers
function expect_mask_error(tc, src, prm, id, msg)
m = 'toolkit_checks_tmp'; if bdIsLoaded(m), close_system(m, 0); end
new_system(m); c = onCleanup(@() close_system(m, 0));
set_param(m, 'DataDictionary', 'toolkit_test.sldd');
load_system(strtok(src, '/'));
w = warning('off', 'all'); cw = onCleanup(@() warning(w));
me = [];
try
    add_block(src, [m '/b'], prm{:});
    set_param(m, 'SimulationCommand', 'update');
catch me
end
tc.assertNotEmpty(me, sprintf('%s %s: no error', src, strjoin(prm, ' ')));
[ids, msgs] = chain(me);
tc.verifyTrue(any(ids == id), sprintf('%s: expected %s, got %s', src, id, strjoin(ids, ', ')));
if nargin > 4, tc.verifyTrue(any(contains(msgs, msg)), sprintf('%s: message without "%s"', src, msg)); end
end

function [ids, msgs] = chain(me)
ids = string(me.identifier); msgs = string(me.message);
for k = 1:numel(me.cause), [i, s] = chain(me.cause{k}); ids = [ids i]; msgs = [msgs s]; end %#ok<AGROW>
end

function [names, lits, vals, st] = dict_enums()
dd = Simulink.data.dictionary.open('enums.sldd'); c = onCleanup(@() close(dd));
e = find(getSection(dd, 'Design Data')); e = e(arrayfun(@(x) isa(getValue(x), 'Simulink.data.dictionary.EnumTypeDefinition'), e));
names = string({e.Name}); lits = cell(size(e)); vals = lits; st = strings(size(e));
for k = 1:numel(e)
    d = getValue(e(k)); lits{k} = string({d.Enumerals.Name}); vals{k} = cellfun(@str2double, {d.Enumerals.Value});
    st(k) = string(d.StorageType);
end
end

function d = diag_of(mdl)
cs = getActiveConfigSet(mdl);
d = {get_param(cs, 'IntegerOverflowMsg'), get_param(cs, 'IntegerSaturationMsg')};
end

function f = code_files(dir_, shared)
% the model's .c/.h files and the shared utility files they include
f = [dir(fullfile(dir_, '*.c')); dir(fullfile(dir_, '*.h'))]; f = string(fullfile({f.folder}, {f.name}))';
inc = regexp(strjoin(arrayfun(@fileread, f, 'UniformOutput', false), newline), '#\s*include\s*"([^"]+)"', 'tokens');
inc = unique(string(cellfun(@(c) c{1}, inc, 'UniformOutput', false)));
for h = inc
    for x = [h, replace(h, '.h', '.c')]
        p = fullfile(shared, x); if isfile(p), f(end+1, 1) = p; end %#ok<AGROW>
    end
end
f = unique(f); f = f(~endsWith(f, "rtwtypes.h"));   % platform typedefs only (declared, not used)
end
