function add_pil_case(ts, mdl, name, inFile, blFile)
%ADD_PIL_CASE PIL test case for a library test model on the selected PIL target board (pil_target).
% Attaches the configuration set 'ToolkitERT_PIL' to mdl (copy of its ToolkitERT without portable
% word sizes; ToolkitERT stays active for MIL/SIL), saves mdl, and adds test case `name` to suite
% ts: mdl itself in PIL mode with that configuration set, same input and baseline as MIL/SIL, zero
% tolerance, tag 'PIL'.
% The pre-load callback pil_target('check', mdl) fails the case when the target is None, else sets
% the target's toolchain, device and denormal behavior in ToolkitERT_PIL and sends the code to
% work/codegen_pil_<target>/<mdl> + work/cache_pil_<target>/<mdl>: its configuration differs from SIL's,
% which _sharedutils in work/codegen does not allow. The cleanup callback restores work/codegen.
if ~isempty(getConfigSet(mdl, 'ToolkitERT_PIL')), detachConfigSet(mdl, 'ToolkitERT_PIL'); end
cs = copy(getConfigSet(mdl, 'ToolkitERT')); cs.Name = 'ToolkitERT_PIL';
set_param(cs, 'PortableWordSizes', 'off');
attachConfigSet(mdl, cs, true);
save_system(mdl);

gen = ['Simulink.fileGenControl(''set'', ''CacheFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''%s''), ' ...
       '''CodeGenFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''%s''), ''createDir'', true);'];
tc = createTestCase(ts, 'baseline', name);
setProperty(tc, 'Model', mdl, 'SimulationMode', 'Processor-in-the-Loop (PIL)', ...
    'ConfigSetOverrideSetting', 2, 'ConfigSetName', 'ToolkitERT_PIL', ...
    'PreloadCallback', sprintf('pil_target(''check'', ''%s'');', mdl), 'CleanupCallback', sprintf(gen, 'cache', 'codegen'));
tc.Tags = 'PIL';
tin = addInput(tc, inFile); map(tin, 0);                              % 0 = map by block name
bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
