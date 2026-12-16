function make_module(root, p, mod, ins, outs)
%MAKE_MODULE Create modules/<mod>/<mod>.slx once (docs/manager_design.md Phase 2): dictionary <name>.sldd,
%   ConfigSetRef ProjectERT_SIL, typed inports at Ts_<mod> on the left, typed outports on the
%   right; each output k driven by a Data Type Conversion of input k (same kind of type) or by a
%   Constant with the port's initial value; unused inputs terminated; Description and the MAB
%   annotation. After this the model belongs to the user. ins / outs: struct (name, type, dims).
task = p.modules{cellfun(@(m) strcmp(m.name, mod), p.modules)}.task;
ts = ['Ts_' mod];
d = fullfile(root, 'modules', mod);
mkdir(d);
new_system(mod);
c = onCleanup(@() close_system(mod, 0));
set_param(mod, 'DataDictionary', [p.name '.sldd']);
ref = Simulink.ConfigSetRef;
ref.Name = 'ProjectERT_SIL';
ref.SourceName = 'ProjectERT_SIL';
attachConfigSet(mod, ref);
setActiveConfigSet(mod, ref.Name);
desc = sprintf(['Module %s of project %s: runs in task %s, every %s s. Rate-dependent blocks ' ...
    '(lib_signal / lib_timers TaskRate, Unit Delays) use %s, so the module stays single-rate ' ...
    'when it moves to another task (toolkit generate checks it).'], mod, p.name, task, ts, ts);
set_param(mod, 'Description', desc);

y = @(k) 60 + 60 * (k - 1);
for k = 1:numel(ins)
    add_block('simulink/Sources/In1', [mod '/' ins(k).name], 'OutDataTypeStr', ins(k).type, ...
        'PortDimensions', ins(k).dims, 'SampleTime', ts, 'Position', [40 y(k) 70 y(k)+14]);
end
for k = 1:numel(outs)
    add_block('simulink/Sinks/Out1', [mod '/' outs(k).name], 'OutDataTypeStr', outs(k).type, ...
        'PortDimensions', outs(k).dims, 'Position', [480 y(k) 510 y(k)+14]);
end
for k = 1:numel(outs)
    o = outs(k);
    b = [mod '/' o.name '_src'];
    if k <= numel(ins) && (strcmp(ins(k).type, o.type) || ...
            ~startsWith(ins(k).type, 'Enum:') && ~startsWith(o.type, 'Enum:'))
        add_block('simulink/Signal Attributes/Data Type Conversion', b, 'OutDataTypeStr', o.type, ...
            'RndMeth', 'Simplest', 'SaturateOnIntegerOverflow', 'on', 'Position', [240 y(k)-3 320 y(k)+17]);
        add_line(mod, [ins(k).name '/1'], [o.name '_src/1'], 'autorouting', 'on');
    else
        add_block('simulink/Sources/Constant', b, 'Value', tk.init_value(o.type, o.dims), ...
            'OutDataTypeStr', o.type, 'SampleTime', ts, 'Position', [240 y(k)-3 320 y(k)+17]);
    end
    h = add_line(mod, [o.name '_src/1'], [o.name '/1'], 'autorouting', 'on');
    set_param(h, 'Name', o.name);
end
for k = numel(outs)+1:numel(ins)
    add_block('simulink/Sinks/Terminator', [mod '/' ins(k).name '_unused'], 'Position', [240 y(k) 260 y(k)+14]);
    add_line(mod, [ins(k).name '/1'], [ins(k).name '_unused/1'], 'autorouting', 'on');
end

% MAB jc_0603: annotation with Input: / Description: / Output: in this order
lst = @(s) strjoin(arrayfun(@(x) sprintf('%s (%s)', x.name, x.type), s, 'UniformOutput', false), ', ');
w = @(tag, s) strjoin(textwrap({[tag ' ' s]}, 90), newline);
if isempty(ins), il = '-'; else, il = lst(ins); end
if isempty(outs), ol = '-'; else, ol = lst(outs); end
txt = strjoin({w('Input:', il), w('Description:', [desc ' Replace the boilerplate ' ...
    '(conversions / initial values) by the module logic.']), w('Output:', ol)}, newline);
a = Simulink.Annotation([mod '/description']);
a.Text = txt;
a.HorizontalAlignment = 'left';
n = numel(strsplit(txt, newline));
a.Position = [20 -20-14*n 600 -20];
save_system(mod, fullfile(d, [mod '.slx']));
addpath(d);                                        % the wrapper reads its ports in this transaction
tk.fail_point('model');
end
