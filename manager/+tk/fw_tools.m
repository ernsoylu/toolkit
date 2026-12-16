function [tools, loc] = fw_tools(root)
%FW_TOOLS Preconditions of the Firmware level (docs/manager_design.md "Host") and the tool identities the
%   build manifest hashes. Errors (toolkit:missingTool) name every missing tool at once.
%   tools: struct of text (tk.input_hash): toolkit, sdk, freertos, gcc, matlab
%   loc:   rp2040pil.paths() (Sdk, FreeRTOS, GccBin, PicotoolCache, Flash)
loc = rp2040pil.paths();
gcc = fullfile(loc.GccBin, 'arm-none-eabi-gcc');
miss = {};
for c = {'cmake', 'make'}
    [st, ~] = tk.run({'sh', '-c', ['command -v ' c{1}]});
    if st ~= 0, miss{end+1} = c{1}; end %#ok<AGROW>
end
chk = {fullfile(loc.Sdk, 'pico_sdk_init.cmake'), sprintf('Pico SDK (PICO_SDK_PATH = %s)', loc.Sdk); ...
       fullfile(loc.FreeRTOS, 'portable', 'ThirdParty', 'GCC', 'RP2040', 'FreeRTOS_Kernel_import.cmake'), ...
       sprintf('FreeRTOS kernel with the RP2040 SMP port (FREERTOS_KERNEL_PATH = %s)', loc.FreeRTOS); ...
       gcc, sprintf('arm-none-eabi-gcc (RP2040_GCC_BIN = %s)', loc.GccBin)};
for k = 1:size(chk, 1)
    if ~isfile(chk{k, 1}), miss{end+1} = chk{k, 2}; end %#ok<AGROW>
end
if ~isempty(miss)
    error('toolkit:missingTool', 'toolkit build needs (Firmware level): %s.', strjoin(miss, '; '));
end
v = strtrim(tk.run({gcc, '--version'}));
tools = struct('toolkit', git_id(fullfile(root, 'toolkit')), 'sdk', git_id(loc.Sdk), ...
    'freertos', git_id(loc.FreeRTOS), 'gcc', strtok(v, newline), 'matlab', version);
end

function s = git_id(d)
% commit (+ " dirty" with uncommitted changes), or "none" outside git
[st, c] = tk.run({'git', '-C', d, 'rev-parse', 'HEAD'});
if st ~= 0, s = 'none'; return; end
s = strtrim(c);
if strtrim(tk.run({'git', '-C', d, 'status', '--porcelain', '--untracked-files=no'})) ~= ""
    s = [s ' dirty'];
end
end
