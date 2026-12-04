function t = pil_target(sel, mdl)
%PIL_TARGET PIL target of the project: 0 None, 1 RP2040, 2 ESP8266.
%   t = pil_target()            current target name ('None' | 'RP2040' | 'ESP8266')
%   pil_target('RP2040')        set it by name or number (pil_target(1)); kept across sessions
%   pil_target('ask')           choose in a dialog (project startup; default = last choice)
%   pil_target('check', mdl)    pre-load of a PIL test case: error if None; else point mdl's
%                               configuration set ToolkitERT_PIL at the target (toolchain, device;
%                               runs its setup if the toolchain is missing) and send code to
%                               work/codegen_pil_<target>/<mdl> + work/cache_pil_<target>/<mdl>
% Project startup asks, unless the environment variable TOOLKIT_PIL_TARGET names the target
% (no dialog: scripts, CI) or MATLAB has no desktop (keeps the last choice).
names = {'None', 'RP2040', 'ESP8266'};
cur = getpref('toolkit', 'PILTarget', 'None');
if nargin == 0, t = cur; return; end
sel = char(string(sel));
switch lower(sel)
    case 'check'
        switch cur
            case 'RP2040'   % Cortex-M0+: denormals flushed by the SDK's float routines
                tc = rp2040pil.paths().Toolchain;  setup = @setup_rp2040_pil;
                prm = {'ProdHWDeviceType', 'ARM Compatible->ARM Cortex-M', 'DenormalBehavior', 'FlushToZero'};
            case 'ESP8266'  % lx106: libgcc soft float keeps denormals
                tc = esp8266pil.paths().Toolchain; setup = @setup_esp8266_pil;
                prm = {'ProdHWDeviceType', esp8266pil.paths().Device, 'DenormalBehavior', 'GradualUnderflow'};
            otherwise, error('pil_target:none', 'PIL target is None: PIL tests are disabled. Select one with pil_target(''RP2040'').');
        end
        if ~any(strcmp(coder.make.getToolchains, tc)), setup(); end
        % device first (it resets the other hardware settings); Generic devices leave byte order
        % and signed division Unspecified / Undefined: both boards are little endian, C99 division
        prm = [prm, {'ProdEndianess', 'LittleEndian', 'ProdIntDivRoundTo', 'Zero', 'Toolchain', tc}];
        load_system(mdl);
        cs = getConfigSet(mdl, 'ToolkitERT_PIL');
        for k = 1:2:numel(prm)
            if ~strcmp(get_param(cs, prm{k}), prm{k+1}), set_param(cs, prm{k}, prm{k+1}); end
        end
        % one folder per target and model: a model left changed in memory (e.g. by a PIL run cut
        % off by a USB disconnect) cannot clash with another model's _sharedutils
        w = fullfile(char(currentProject().RootFolder), 'work');
        Simulink.fileGenControl('set', 'CacheFolder', fullfile(w, ['cache_pil_' lower(cur)], mdl), ...
            'CodeGenFolder', fullfile(w, ['codegen_pil_' lower(cur)], mdl), 'createDir', true);
        t = cur; return;
    case 'ask'
        k = listdlg('ListString', strcat(string(0:2)', '. ', names'), 'SelectionMode', 'single', ...
            'InitialValue', find(strcmp(names, cur)), 'Name', 'PIL target', ...
            'PromptString', 'PIL target for this project:', 'ListSize', [220 80]);
        if isempty(k), k = 1; end                                     % cancel = None
        t = names{k};
    otherwise
        k = str2double(sel);
        if ~isnan(k) && any(k == 0:2), t = names{k + 1};
        else
            m = strcmpi(names, sel);
            assert(any(m), 'pil_target:unknown', 'Unknown PIL target "%s" (None, RP2040, ESP8266 or 0..2).', sel);
            t = names{m};
        end
end
setpref('toolkit', 'PILTarget', t);
fprintf('PIL target: %s\n', t);
end
