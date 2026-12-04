function add_pil_case(ts, mdl, name, inFile, blFile)
%ADD_PIL_CASE PIL test case for a library test model on the RP2040 board (target: pil/rp2040).
% Attaches the configuration set 'ToolkitERT_PIL' to mdl (copy of its ToolkitERT: RP2040
% toolchain, no portable word sizes, flush-to-zero denormals as on the target; ToolkitERT stays
% active for MIL/SIL), saves mdl, and adds test case `name` to suite ts: mdl itself in PIL mode
% with that configuration set, same input and baseline as MIL/SIL, zero tolerance, tag 'PIL'.
% PIL code goes to work/codegen_pil + work/cache_pil (pre-load / cleanup callbacks): its
% configuration differs from SIL's, which _sharedutils in work/codegen does not allow.
% The pre-load callback first runs pil_target('check'): the case fails unless the selected PIL
% target is one that is implemented (RP2040).
% Skipped with a warning when the RP2040 toolchain cannot be set up (no Pico SDK / compiler).
tcName = rp2040pil.paths().Toolchain;
if ~any(strcmp(coder.make.getToolchains, tcName))
    try
        setup_rp2040_pil();
    catch err
        warning('add_pil_case:noTarget', 'No PIL case for %s: %s', mdl, err.message);
        return;
    end
end
if ~isempty(getConfigSet(mdl, 'ToolkitERT_PIL')), detachConfigSet(mdl, 'ToolkitERT_PIL'); end
cs = copy(getConfigSet(mdl, 'ToolkitERT')); cs.Name = 'ToolkitERT_PIL';
set_param(cs, 'Toolchain', tcName, 'PortableWordSizes', 'off', 'DenormalBehavior', 'FlushToZero');
attachConfigSet(mdl, cs, true);
save_system(mdl);

gen = ['Simulink.fileGenControl(''set'', ''CacheFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''%s''), ' ...
       '''CodeGenFolder'', fullfile(char(currentProject().RootFolder), ''work'', ''%s''), ''createDir'', true);'];
tc = createTestCase(ts, 'baseline', name);
setProperty(tc, 'Model', mdl, 'SimulationMode', 'Processor-in-the-Loop (PIL)', ...
    'ConfigSetOverrideSetting', 2, 'ConfigSetName', 'ToolkitERT_PIL', ...
    'PreloadCallback', ['pil_target(''check''); ' sprintf(gen, 'cache_pil', 'codegen_pil')],'CleanupCallback', sprintf(gen, 'cache', 'codegen'));
tc.Tags = 'PIL';
tin = addInput(tc, inFile); map(tin, 0);                              % 0 = map by block name
bc = addBaselineCriteria(tc, blFile); bc.AbsTol = 0;
end
