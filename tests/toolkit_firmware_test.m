classdef (TestTags = {'Firmware'}) toolkit_firmware_test < matlab.unittest.TestCase
    %TOOLKIT_FIRMWARE_TEST Project manager firmware scenarios (docs/manager_design.md Phase 4), not part of
    %   `buildtool check`: they need the Firmware level (Pico SDK, arm-none-eabi-gcc, FreeRTOS
    %   kernel; `buildtool firmware`), the board case also one RP2040 on USB (tag RP2040):
    %   runtests('tests/toolkit_firmware_test.m', 'Tag', 'RP2040'); the bench case a wired one
    %   (tag RP2040Bench). Each runs manager_scenario in
    %   a separate MATLAB on a copy of the shared base project (manager_fixture).

    methods (TestClassTeardown)
        function clear(~)
            manager_fixture('clear');
        end
    end

    methods (Test)
        function testFirmwareScenario(tc)
            % full build with manifest; flash refuses a changed project and a failed link
            manager_fixture('scenario', tc, 'firmware');
        end
    end

    methods (Test, TestTags = {'RP2040'})
        function testBoardScenario(tc)
            % flash, the board reports the build id, no fault after 5 s
            manager_fixture('scenario', tc, 'board');
        end
    end

    methods (Test, TestTags = {'RP2040Bench'})
        function testBenchScenario(tc)
            % Phase 5 inputs on a wired board (jumpers in manager_scenario 'bench'):
            % runtests('tests/toolkit_firmware_test.m', 'Tag', 'RP2040Bench')
            manager_fixture('scenario', tc, 'bench');
        end
    end
end
