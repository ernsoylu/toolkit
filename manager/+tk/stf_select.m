function stf_select(hDlg, hSrc)
%STF_SELECT SelectCallback of toolkit_ert.tlc: a target derived from ert.tlc starts with every
%   compliance flag off; declare the ones ert.tlc has (model reference, parallel builds ...).
for f = {'ModelReferenceCompliant', 'ModelStepFunctionPrototypeControlCompliant', 'CompOptLevelCompliant', ...
        'ParMdlRefBuildCompliant', 'CPPClassGenCompliant', 'ConcurrentExecutionCompliant', 'UseToolchainInfoCompliant'}
    slConfigUISetVal(hDlg, hSrc, f{1}, 'on');
    slConfigUISetEnabled(hDlg, hSrc, f{1}, false);
end
end
