%PROJECT_STARTUP Runs when the toolkit project opens.
% 1. PIL target selection (pil_target): TOOLKIT_PIL_TARGET if set, else a dialog on the desktop
%    when toolkit is the top-level project, else the last choice (no dialog when toolkit is a
%    project referenced by a project that `toolkit new` made). PIL test cases refuse to run when
%    it is None.
% 2. The coder target registry may already be cached from before the project put pil/rp2040 on
%    the path; then the RP2040 PIL connectivity (rtwTargetInfo.m) is missing and PIL fails with
%    PIL:pil:PILNoMatchingConfigs. Reload it now that rtwTargetInfo.m is visible.
% 3. The toolkit boards in Model Settings > Hardware board (session only, tk.register_boards).
if ~isempty(getenv('TOOLKIT_PIL_TARGET'))
    pil_target(getenv('TOOLKIT_PIL_TARGET'));
elseif usejava('desktop') && strcmp(char(matlab.project.rootProject().RootFolder), ...
        char(currentProject().RootFolder))      % inside startup: currentProject = toolkit (S2)
    pil_target('ask');
else
    fprintf('PIL target: %s (change with pil_target)\n', pil_target());
end
RTW.TargetRegistry.getInstance('reset');
tk.register_boards();
