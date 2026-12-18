function stf_apply(hDlg, hSrc, raise)
%STF_APPLY PostApplyCallback of toolkit_ert.tlc: Apply / OK in Model Settings with the "Toolkit" tab.
%   A board or watchdog that differs from project.json runs toolkit board set / toolkit set
%   watchdog_ms (one transaction each, as on the command line). The dialog's own edit of the
%   configuration (an entry of <name>_gen.sldd) is discarded first: generate writes these values from
%   project.json, and a transaction refuses a dictionary with unsaved changes. A refused value leaves
%   the project as it was: in the dialog an error box and the fields back to project.json (Simulink
%   only prints a callback's error as a warning, and OK would apply the refused value again); RAISE
%   true (tests): the command's error.
cs = hSrc;
if ~isa(cs, 'Simulink.ConfigSet'), cs = hSrc.getConfigSet(); end
[~, root, p] = tk.ctx();
b = strtrim(char(get_param(cs, 'TkBoard')));
w = get_param(cs, 'TkWatchdogMs');
if ischar(w), w = str2double(w); end
if strcmp(b, p.board) && isequal(w, p.watchdog_ms), return; end
discardChanges(Simulink.data.dictionary.open(fullfile(root, 'sldd', [p.name '_gen.sldd'])));
try
    if ~strcmp(b, p.board), toolkit('board', 'set', b); end
    if ~isequal(w, p.watchdog_ms), toolkit('set', 'watchdog_ms', w); end
catch me
    if nargin > 2 && raise, rethrow(me); end
    [~, ~, p] = tk.ctx();                           % as saved: the board may have changed, the watchdog not
    try
        slConfigUISetVal(hDlg, hSrc, 'TkBoard', p.board);
        slConfigUISetVal(hDlg, hSrc, 'TkWatchdogMs', p.watchdog_ms);
    catch
        set_param(cs, 'TkBoard', p.board, 'TkWatchdogMs', p.watchdog_ms);
    end
    fprintf('Toolkit tab: not applied: %s\n', me.message);
    errordlg(me.message, 'Toolkit: not applied', 'modal');
end
end
