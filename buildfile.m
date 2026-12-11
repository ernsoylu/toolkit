function plan = buildfile
%BUILDFILE Build tasks of the toolkit project (run with buildtool from the project root).
%   buildtool              % = buildtool check: host suite (MIL/SIL) + toolkit_checks, no board
%   buildtool ci           % the unlicensed subset of check (GitHub-hosted CI: no Coder / Coverage)
%   buildtool pil          % the 5 PIL cases on the board selected by TOOLKIT_PIL_TARGET
%   buildtool firmware     % project manager firmware build (Pico SDK + FreeRTOS, no board)
%   buildtool regenerate   % rebuild every library and test model (builder order matters)
% Results (JUnit XML) go to work/results. A failed or incomplete test fails the task.
plan = buildplan(localfunctions);
plan.DefaultTasks = "check";
end

function checkTask(~)
% Host suite: 14 MIL/SIL cases (no PIL) + toolkit_checks (masks, enums, configs, project, code)
% + toolkit_manager (project manager; its scenarios run in separate MATLAB processes)
open_project("None");
s = testsuite('tests/toolkit_test.mldatx'); s = s(~contains({s.Name}, 'PIL'));
run_suite([s, testsuite('tests/toolkit_checks_test.m'), testsuite('tests/toolkit_manager_test.m')], "host");
end

function ciTask(~)
% GitHub-hosted CI (.github/workflows/ci.yml): the part of `check` that runs without Simulink /
% Embedded Coder, Simulink Coverage, a licence for child MATLAB processes or pioasm, i.e. the MIL
% cases, the model checks and the manager's in-process tests. The rest (SIL, code checks,
% coverage, scenarios) needs a licensed machine: buildtool check.
open_project("None");
s = [testsuite('tests/toolkit_test.mldatx'), testsuite('tests/toolkit_checks_test.m'), ...
     testsuite('tests/toolkit_manager_test.m')];
n = string({s.Name});
licensed = contains(n, ["SIL" "PIL"]) | endsWith(n, ["Scenario" "/testIntegerCode" ...
    "/testConsumerExample" "/testTimerCoverage" "/testPioPrograms"]);
fprintf('ci: %d tests, %d left to buildtool check (licensed products)\n', sum(~licensed), sum(licensed));
run_suite(s(~licensed), "ci");
end

function pilTask(~)
% PIL cases (tag PIL) on the board selected by TOOLKIT_PIL_TARGET (RP2040 / ESP8266)
tgt = string(getenv('TOOLKIT_PIL_TARGET'));
assert(any(tgt == ["RP2040" "ESP8266"]), 'Set TOOLKIT_PIL_TARGET to RP2040 or ESP8266.');
open_project(tgt);
s = testsuite('tests/toolkit_test.mldatx'); s = s(contains({s.Name}, 'PIL'));
[~, sha] = system('git rev-parse --short HEAD');
run_suite(s, "pil_" + lower(tgt) + "_" + strtrim(string(sha)));
end

function firmwareTask(~)
% Project manager firmware scenario (tag Firmware, without the board cases RP2040 / RP2040Bench)
open_project("None");
s = testsuite('tests/toolkit_firmware_test.m');
run_suite(s(~cellfun(@(t) any(startsWith(t, 'RP2040')), {s.Tags})), "firmware");   % RP2040, RP2040Bench: boards
end

function regenerateTask(~)
% Rebuild libraries, then test models: CAN before DataTypes (AliveStatus enum)
open_project("None");
b = ["script/build_lib_logic.m" "script/build_lib_timers.m" "script/build_lib_bits.m" ...
     "script/build_lib_can.m" "script/build_lib_math.m" "script/build_lib_signal.m" ...
     "tests/build_types_test.m" "tests/build_lib_test.m" "tests/build_timers_test.m" ...
     "tests/build_bits_test.m" "tests/build_math_test.m" "tests/build_signal_test.m" ...
     "examples/build_temp_control.m"];
before = deleted_files();                         % the user's own deletions: never restored
for k = 1:numel(b)
    fprintf('** %s\n', b(k));
    try
        evalin('base', sprintf('run(''%s'');', b(k)));
        evalin('base', 'clear');                  % no enum values left in the workspace
    catch me
        % builders delete their model before saving the new one: git holds the last good copy
        lost = setdiff(deleted_files(), before);
        for f = lost(:)', system(sprintf('git checkout -- "%s"', f)); end
        rethrow(me);
    end
end
end

function f = deleted_files()
% tracked files missing from the working tree (string column, empty when none)
[~, o] = system('git ls-files --deleted');
f = splitlines(strip(string(o)));
f = f(f ~= "");
end

function open_project(tgt)
setenv('TOOLKIT_PIL_TARGET', tgt);                % startup dialog would block a batch run
try, currentProject; catch, openProject(pwd); end
end

function run_suite(s, name)
import matlab.unittest.TestRunner
import matlab.unittest.plugins.XMLPlugin
d = fullfile(pwd, 'work', 'results'); if ~isfolder(d), mkdir(d); end
r = TestRunner.withTextOutput;
r.addPlugin(XMLPlugin.producingJUnitFormat(fullfile(d, name + ".xml")));
res = r.run(s); disp(table(res));
assertSuccess(res);
end
