function c = stf(base)
%STF A copy of config set BASE (ERT) on toolkit_ert.tlc, the system target file with the "Toolkit"
%   tab in Model Settings > Code Generation. Switching the system target file resets about a dozen
%   code options to their ERT defaults (signed shifts, parentheses, non-finite support, shared
%   utilities ...): every option is put back to BASE's value, so only SystemTargetFile and the
%   Toolkit tab's own options (TkBoard, TkWatchdogMs) differ (testToolkitStf). Some options only
%   take after another one (GenerateSharedConstants needs the shared utilities back): up to 3 passes.
c = copy(base);
set_param(c, 'SystemTargetFile', 'toolkit_ert.tlc');
n = setdiff(fieldnames(get_param(base, 'ObjectParameters')), {'Name', 'SystemTargetFile'});
for pass = 1:3
    changed = false;
    for i = 1:numel(n)
        try
            v = get_param(base, n{i});
            if ~isequal(v, get_param(c, n{i}))
                set_param(c, n{i}, v);
                changed = true;
            end
        catch                                       % read-only or not applicable here: the test checks
        end
    end
    if ~changed, return; end
end
end
