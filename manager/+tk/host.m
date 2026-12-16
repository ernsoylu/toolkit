function host()
%HOST Preconditions of the Model level (docs/manager_design.md "Host"): Linux, MATLAB R2025b or newer with
%   the CI product set, git. Each command checks its own level only.
if ~isunix || ismac
    error('toolkit:host', 'The toolkit manager runs on Linux only (v1).');
end
if isMATLABReleaseOlderThan("R2025b")
    error('toolkit:host', 'The toolkit manager needs MATLAB R2025b or newer.');
end
need = {'Simulink', 'Stateflow', 'Fixed-Point Designer', 'MATLAB Coder', 'Simulink Coder', ...
        'Embedded Coder', 'Simulink Test'};
v = ver;
miss = setdiff(need, {v.Name});
if ~isempty(miss)
    error('toolkit:missingTool', 'Missing MathWorks products: %s.', strjoin(miss, ', '));
end
[s, ~] = tk.run({'git', '--version'});
if s ~= 0
    error('toolkit:missingTool', 'git not found on the PATH (needed by every toolkit command).');
end
end
