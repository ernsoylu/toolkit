%PROJECT_STARTUP Runs when the toolkit project opens.
% 1. PIL target selection (pil_target): TOOLKIT_PIL_TARGET if set, else a dialog on the desktop,
%    else the last choice. PIL test cases refuse to run when it is None.
% 2. The coder target registry may already be cached from before the project put pil/rp2040 on
%    the path; then the RP2040 PIL connectivity (rtwTargetInfo.m) is missing and PIL fails with
%    PIL:pil:PILNoMatchingConfigs. Reload it now that rtwTargetInfo.m is visible.
if ~isempty(getenv('TOOLKIT_PIL_TARGET'))
    pil_target(getenv('TOOLKIT_PIL_TARGET'));
elseif usejava('desktop')
    pil_target('ask');
else
    fprintf('PIL target: %s (change with pil_target)\n', pil_target());
end
RTW.TargetRegistry.getInstance('reset');
