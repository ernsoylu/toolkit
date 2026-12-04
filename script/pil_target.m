function t = pil_target(sel)
%PIL_TARGET PIL target of the project: 0 None, 1 RP2040, 2 ESP8266 (stub, not implemented yet).
%   t = pil_target()            current target name ('None' | 'RP2040' | 'ESP8266')
%   pil_target('RP2040')        set it by name or number (pil_target(1)); kept across sessions
%   pil_target('ask')           choose in a dialog (project startup; default = last choice)
%   pil_target('check')         error unless PIL can run on the selected target (PIL test cases)
% Project startup asks, unless the environment variable TOOLKIT_PIL_TARGET names the target
% (no dialog: scripts, CI) or MATLAB has no desktop (keeps the last choice).
names = {'None', 'RP2040', 'ESP8266'};
cur = getpref('toolkit', 'PILTarget', 'None');
if nargin == 0, t = cur; return; end
sel = char(string(sel));
switch lower(sel)
    case 'check'
        switch cur
            case 'RP2040'
            case 'ESP8266', error('pil_target:notImplemented', 'ESP8266 PIL is not implemented yet. Select RP2040 with pil_target(''RP2040'').');
            otherwise, error('pil_target:none', 'PIL target is None: PIL tests are disabled. Select one with pil_target(''RP2040'').');
        end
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
