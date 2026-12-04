function add_masked_block(b, pos, desc, prm, init, disp_, selfmod)
%ADD_MASKED_BLOCK Masked library Subsystem used by the build_lib_* scripts.
%   prm rows: {Name, Type, Prompt, Value[, popup options]}. Type 'edit' (evaluated),
%   'text' (edit, not evaluated: type names), 'popup' (not evaluated), 'checkbox'.
add_block('built-in/Subsystem', b, 'Position', pos, 'Description', desc);
mk = Simulink.Mask.create(b); mk.Type = get_param(b,'Name'); mk.Description = desc;
for k = 1:size(prm,1)
    t = prm{k,2}; a = {'Name',prm{k,1},'Prompt',prm{k,3},'Value',prm{k,4}};
    switch t
        case 'text',  a = [a {'Type','edit','Evaluate','off'}];                       %#ok<AGROW>
        case 'popup', a = [a {'Type','popup','TypeOptions',prm{k,5},'Evaluate','off'}]; %#ok<AGROW>
        otherwise,    a = [a {'Type',t}];                                              %#ok<AGROW>
    end
    mk.addParameter(a{:});
end
mk.SelfModifiable = selfmod; mk.Initialization = init; mk.Display = disp_; mk.IconUnits = 'normalized';
end
