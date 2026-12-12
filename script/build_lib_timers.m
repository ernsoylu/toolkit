%BUILD_LIB_TIMERS Build lib/lib_timers_core.slx (the TimerChart Stateflow charts) and
% lib/lib_timers.slx (masked timer blocks, each a link to a TimerChart with its mode).
% Re-run after changing the chart or a mask (deletes and recreates both libraries).
% Mask initialization is shared: lib/timer_mask_init.m.
%
% TimerChart semantics (all modes, N = PT/TaskRate steps, ET in the time type):
%   - top level: Reset + one state per TimerMode (TMode, constant, picks it)
%   - first step / leaving Reset: the mode's entry path evaluates IN exactly like the
%     transitions of its initial state, so IN is read at every step including the first
%     ('Execute at initialization' off, MAB jc_0712)
%   - ET += inc every step (inc = DT in counting states, 0 elsewhere), then the
%     transitions of the active state are checked against the current PT/PT_off
%   - R: Reset (outputs as at power-up, wins over IN); the step after R is a power-up step

proj = currentProject; ld = fullfile(char(proj.RootFolder),'lib');
core = 'lib_timers_core'; L = 'lib_timers';
for m = {L, core}, if bdIsLoaded(m{1}), close_system(m{1},0); end, end

% ---------------------------------------------------------------- charts
% TimerChart: all modes (main chart, used by TimerCore). TimerChart_<mode>: the same states for
% one block's mode(s) only. Stateflow cannot drop unused mode groups per instance (the mode
% comes from the mask, variant transitions only see base/dictionary variables), so the
% specific blocks link to a chart that contains only their modes.
f = fullfile(ld,[core '.slx']); if isfile(f), delete(f); end
new_system(core,'Library');
M = timer_modes(); names = {M.name};
charts = {'TimerChart', names; 'TimerChart_TON',{'TON'}; 'TimerChart_TOF',{'TOF'}
          'TimerChart_TP',{'TP','TPR'}; 'TimerChart_TONR',{'TONR'}; 'TimerChart_DEB',{'DEB'}
          'TimerChart_BLINK',{'BLINK'}; 'TimerChart_MINONOFF',{'MINONOFF'}};
for c = 1:size(charts,1)
    make_chart(core, charts{c,1}, M(ismember(names, charts{c,2})), [60+mod(c-1,4)*220 60+floor((c-1)/4)*200]);
end
% readable layout (orthogonal, left to right) when the MATLAB Agentic Toolkit is installed;
% otherwise the generated geometry above is kept (valid, but crowded)
if exist('applySFAutolayout','file')
    applySFAutolayout(core, layout.LayoutStateManager.instance(), dictionary, [], ...
        struct('type','orthogonal','orientation','left_to_right'));
else
    warning('build_lib_timers:NoLayout','applySFAutolayout not found: chart layout not arranged.');
end
set_param(core,'EnableLBRepository','off');
save_system(core, f); addFile(proj, f);

% ---------------------------------------------------------------- lib_timers
% Layout (MAB): inports left (x 20), constants x 150, chart x 300, outports right (x 480),
% every block centred on its chart port, orthogonal named lines. timer_mask_init uses the
% same positions when it swaps a port.
f = fullfile(ld,[L '.slx']); if isfile(f), delete(f); end
new_system(L,'Library'); set_param(L,'EnableLBRepository','on');
B = timer_blocks();
for i = 1:numel(B)
    mo = regexp(B(i).pstruct, '''Mode'',''(\w+)''', 'tokens', 'once');
    if isempty(mo), B(i).chart = 'TimerChart'; else, B(i).chart = ['TimerChart_' mo{1}]; end
    b = [L '/' B(i).name]; xb = 40 + mod(i-1,3)*200; yb = 40 + floor((i-1)/3)*140;
    add_block('built-in/Subsystem', b, 'Position',[xb yb xb+110 yb+80], 'Description', B(i).desc);
    add_block([core '/' B(i).chart],[b '/TimerChart'],'Position',[300 30 420 190]);
    y = pp([b '/TimerChart'],'Inport',1); y = y(2);
    yi = y - 10*B(i).watchdog;                          % Watchdog: IN on the == input
    add_block('simulink/Sources/In1',[b '/IN'],'Position',[20 yi-7 50 yi+7], ...
        'OutDataTypeStr', ifc(B(i).watchdog,'Inherit: auto','boolean'));
    if B(i).watchdog       % timeout = TON on "input did not change" (IN == IN(k-1), IN(-1) = 0)
        add_block('simulink/Discrete/Unit Delay',[b '/prev'],'Position',[110 y-5 150 y+25], ...
            'InitialCondition','0','SampleTime','-1','AttributesFormatString',sprintf('IC = %%<InitialCondition>\nTs = %%<SampleTime>'));
        add_block('simulink/Logic and Bit Operations/Relational Operator',[b '/unchanged'], ...
            'Operator','==','InputSameDT','on','Position',[200 y-20 225 y+20]);
        nl(b,'IN/1','unchanged/1','IN');
        q = pp([b '/prev'],'Inport',1); add_line(b, [80 yi; 80 q(2); q]);   % branch after the IN label
        nl(b,'prev/1','unchanged/2','IN_prev');
        nl(b,'unchanged/1','TimerChart/1','IN_unchanged');
    else
        nl(b,'IN/1','TimerChart/1','IN');
    end
    nm = {'R','PT','PT_off'};
    hasOff = any(strcmp(B(i).chart,{'TimerChart','TimerChart_DEB','TimerChart_BLINK','TimerChart_MINONOFF'}));
    for k = 1:2 + hasOff                                % PT_off only where the chart reads it
        y = pp([b '/TimerChart'],'Inport',k+1); y = y(2);
        add_block('simulink/Sources/Constant',[b '/' nm{k}],'Position',[150 y-10 230 y+10]);
        nl(b,[nm{k} '/1'],sprintf('TimerChart/%d',k+1),nm{k});
    end
    y = pp([b '/TimerChart'],'Outport',1); y = y(2);
    add_block('simulink/Sinks/Out1',[b '/Q'],'Position',[480 y-7 510 y+7]);
    y = pp([b '/TimerChart'],'Outport',2); y = y(2);
    add_block('simulink/Sinks/Terminator',[b '/ET'],'Position',[480 y-10 500 y+10]);
    nl(b,'TimerChart/1','Q/1','Q'); nl(b,'TimerChart/2','ET/1','ET');
    note(b, B(i).desc, [ifc(B(i).watchdog,'IN (any data type)','IN (boolean)') ...
        '; R (boolean, optional); PT' ifc(hasOff,', PT_off','') ' (time type, if PT source = Input port)'], ...
        'Q (boolean); ET (time type, optional)');

    mk = Simulink.Mask.create(b); mk.Type = B(i).name; mk.Description = B(i).desc;
    for k = 1:size(B(i).prm,1)
        [n, typ, prompt, v] = B(i).prm{k,:};
        a = {'Name',n,'Type',typ,'Prompt',prompt,'Value',v};
        if strcmp(typ,'popup'), a = [a {'TypeOptions',B(i).opts.(n),'Evaluate','off'}]; end %#ok<AGROW>
        if strcmp(typ,'checkbox'), a = [a {'Evaluate','off'}]; end %#ok<AGROW>
        mk.addParameter(a{:});
    end
    mk.SelfModifiable = 'on';
    mk.Initialization = sprintf(['%% shared: lib/timer_mask_init.m (checks, time type, optional ports)\n' ...
        '[TMode, DT, TaskTs, IC0, SL0, pl_in, pl_out, ETM] = timer_mask_init(gcb, %s);'], B(i).pstruct);
    mk.Display = sprintf(['%s\ncolor(''black'');\n' ...
        'for k = 1:numel(pl_in), port_label(''input'',k,pl_in{k}); end\n' ...
        'for k = 1:numel(pl_out), port_label(''output'',k,pl_out{k}); end'], B(i).icon);
    mk.IconUnits = 'normalized';
    % default port configuration of the library block (TONR: R shown)
    p = struct();
    for k = 1:size(B(i).prm,1)
        v = get_param(b, B(i).prm{k,1}); if strcmp(B(i).prm{k,2},'edit'), v = str2double(v); end
        p.(B(i).prm{k,1}) = v;
    end
    mo = regexp(B(i).pstruct, '''Mode'',''(\w+)''', 'tokens', 'once');
    if ~isempty(mo), p.Mode = mo{1}; end
    if ~isfield(p,'ShowR'), p.ShowR = 'on'; end          % TONR: R always shown
    timer_mask_init(b, p);
end
set_param(L,'Lock','on'); save_system(L, f); addFile(proj, f);
fprintf('%s: %d blocks; %s: %d charts\n', L, numel(B), core, size(charts,1));

% ====================================================================== chart
function make_chart(core, name, M, xy)
blk = [core '/' name];
add_block('sflib/Chart',blk,'Position',[xy xy+[160 120]]);
ch = find(sfroot,'-isa','Stateflow.Chart','Path',blk);
ch.ActionLanguage = 'C'; ch.SaturateOnIntegerOverflow = true;
ch.ExecuteAtInitialization = false;                   % MAB jc_0712: entry paths read IN instead
ch.ChartUpdate = 'DISCRETE'; ch.SampleTime = 'TaskTs';
set_param(blk,'RTWSystemCode','Inline');              % code inline at each instance
desc = sprintf(['lib_timers timer core, modes: %s (TimerMode, enums.sldd). ' ...
    'ET/PT/PT_off share the time type set by the mask (TimeScal*); ET saturates.'], strjoin({M.name},', '));
ch.Description = desc; set_param(blk,'Description',desc);
txt = strjoin([{M.en}, reshape(vertcat(M.states),1,[]), reshape(vertcat(M.tr),1,[])], ' ');
uses = @(n) ~isempty(regexp(txt, ['\<' n '\>'], 'once'));
dd = {'IN','Input','boolean'; 'R','Input','boolean'; 'PT','Input','Inherit: Same as Simulink'
      'PT_off','Input','Inherit: Same as Simulink'; 'Q','Output','boolean'; 'ET','Output','type(PT)'
      'inc','Local','type(PT)'; 'unlocked','Local','boolean'; 'DT','Parameter','type(PT)'
      'IC0','Parameter','boolean'; 'SL0','Parameter','boolean'; 'ETM','Parameter','type(PT)'};
if numel(M) > 1, dd(end+1,:) = {'TMode','Parameter','Enum: TimerMode'}; end
for k = 1:size(dd,1)
    if ~any(strcmp(dd{k,1},{'IN','R','PT','Q','ET','IC0','TMode'})) && ~uses(dd{k,1}), continue; end
    d = Stateflow.Data(ch); d.Name = dd{k,1}; d.Scope = dd{k,2}; d.DataType = dd{k,3};
end

% ---- layout: Reset top right, mode states stacked, substates in a row per mode
lw = @(l) 6.5*max(cellfun(@numel, strsplit(l, newline)));    % label width estimate [px]
sw = 175; sh = 64; H = 420; x0 = 230; y = 150;
G = arrayfun(@(md) max([150, cellfun(lw, md.tr(:,3))' + 20]), M);
W = arrayfun(@(i) 130 + size(M(i).states,1)*sw + (size(M(i).states,1)-1)*G(i) + 70, 1:numel(M));
xR = x0 + max(W) + 120;
J0 = junc(ch, [30 70]);
t = Stateflow.Transition(ch); t.Destination = J0; t.DestinationOClock = 0;
t.SourceEndpoint = [30 30]; t.Midpoint = [30 50];
Rs = Stateflow.State(ch); Rs.Position = [xR 35 200 70];
Rs.LabelString = sprintf('Reset\nen: Q = IC0; ET = 0;');
t = Stateflow.Transition(ch); t.Source = J0; t.Destination = Rs; t.LabelString = '[R]';
t.SourceOClock = 3; t.DestinationOClock = 9; t.ExecutionOrder = 1; lbl(t, -1);
t = Stateflow.Transition(ch); t.Source = Rs; t.Destination = J0; t.LabelString = '[!R]';
t.SourceOClock = 0; t.DestinationOClock = 0; t.Midpoint = [(xR+30)/2 12]; lbl(t, -1);
for i = 1:numel(M)
    md = M(i);
    S = Stateflow.State(ch); S.Position = [x0 y W(i) H];
    S.LabelString = sprintf('%s\n%s', md.name, md.en);
    t = Stateflow.Transition(ch); t.Source = J0; t.Destination = S; t.DestinationOClock = 9;
    t.SourceOClock = 6; t.ExecutionOrder = i + 1;
    if i < numel(M)                                     % last = else
        t.LabelString = sprintf('[TMode == TimerMode.%s]', md.name);
        lp = t.LabelPosition; t.LabelPosition = [40 y+H/2-lp(4)-4 lp(3:4)];
    end
    t = Stateflow.Transition(ch); t.Source = S; t.Destination = Rs; t.LabelString = '[R]';
    t.SourceOClock = 2.5; t.DestinationOClock = 6 + 0.25*(i-1);
    t.Midpoint = [xR - 40, (t.SourceEndpoint(2) + t.DestinationEndpoint(2))/2];
    lp = t.LabelPosition; t.LabelPosition = [t.SourceEndpoint(1)+6 t.SourceEndpoint(2)-lp(4)-2 lp(3:4)];
    % substates in a row
    ns = size(md.states,1); sx = x0 + 130; sy = y + 190;
    st = Stateflow.State.empty;
    for k = 1:ns
        st(k) = Stateflow.State(S); st(k).Position = [sx+(k-1)*(sw+G(i)) sy sw sh];
        pre = ''; if numel(M) > 1, pre = [md.name '_']; end     % MAB jc_0730: unique state names
        st(k).LabelString = sprintf('%s%s\n%s', pre, md.states{k,1}, md.states{k,2});
    end
    idx = @(n) find(strcmp(md.states(:,1), n));
    % entry path: the initial state's transitions, evaluated on entry (first step, after R)
    if ischar(md.init)
        J = junc(S, [sx-45 sy+sh/2]); dflt(S, J); fan(S, J, md.init, md, st, idx, false);
    else                                                % {cond, trueState, falseState}
        Jic = junc(S, [sx-95 sy+sh/2]); dflt(S, Jic);
        Jt = junc(S, [sx-45 sy-110]); Jf = junc(S, [sx-45 sy+sh/2]);
        t = Stateflow.Transition(S); t.Source = Jic; t.Destination = Jt; t.LabelString = ['[' md.init{1} ']'];
        t.ExecutionOrder = 1; t.SourceOClock = 0; t.DestinationOClock = 9;
        t.Midpoint = (t.SourceEndpoint + t.DestinationEndpoint)/2 + [12 0]; lbl(t, -1);   % stay inside S
        t = Stateflow.Transition(S); t.Source = Jic; t.Destination = Jf; t.ExecutionOrder = 2;
        t.SourceOClock = 3; t.DestinationOClock = 9;
        fan(S, Jt, md.init{2}, md, st, idx, true); fan(S, Jf, md.init{3}, md, st, idx, false);
    end
    for k = 1:size(md.tr,1)                             % transitions, listed in priority order
        a = idx(md.tr{k,1}); b = idx(md.tr{k,2}); dk = b - a;
        t = Stateflow.Transition(S); t.Source = st(a); t.Destination = st(b);
        t.LabelString = md.tr{k,3};
        if dk == 1,      t.SourceOClock = 2;   t.DestinationOClock = 10; h = -14;
        elseif dk == -1, t.SourceOClock = 8;   t.DestinationOClock = 4;  h = 14;
        elseif dk > 1,   t.SourceOClock = 0.8; t.DestinationOClock = 11.2; h = -(22+12*dk);
        else,            t.SourceOClock = 6.8; t.DestinationOClock = 5.2;  h = 22-12*dk;
        end
        t.Midpoint = (t.SourceEndpoint + t.DestinationEndpoint)/2 + [0 h];
        lbl(t, sign(h));
    end
    y = y + H + 60;
end
end

function fan(S, J, s0, md, st, idx, above)
% junction J -> the transitions of state s0 (same labels, same priority), else -> s0
rows = find(strcmp(md.tr(:,1), s0)); c = J.Position.Center;
for r = 1:numel(rows)
    t = Stateflow.Transition(S); t.Source = J; t.Destination = st(idx(md.tr{rows(r),2}));
    t.LabelString = md.tr{rows(r),3}; t.ExecutionOrder = r;
    P = S.Position;
    if above, t.SourceOClock = 3; t.DestinationOClock = 11.6 - 0.5*(r-1); yy = c(2) - 20*r;
    else,     t.SourceOClock = 6; t.DestinationOClock = 6.4 + 0.5*(r-1);  yy = t.DestinationEndpoint(2) + 50 + 40*r; end
    m = (t.SourceEndpoint(2) + t.DestinationEndpoint(2))/2;   % keep the arc's control point inside S
    if above, yy = max(yy, (P(2) + 30 + m)/2); else, yy = min(yy, (P(2) + P(4) - 30 + m)/2); end
    t.Midpoint = [(c(1) + t.DestinationEndpoint(1))/2, yy];
    lbl(t, 1 - 2*above);
    assert(t.getParent == S, 'build_lib_timers: entry arc "%s" left state %s', t.LabelString, md.name);
end
t = Stateflow.Transition(S); t.Source = J; t.Destination = st(idx(s0)); t.ExecutionOrder = numel(rows) + 1;
t.SourceOClock = 3; if above, t.DestinationOClock = 0; else, t.DestinationOClock = 9; end
end

function j = junc(parent, c)
j = Stateflow.Junction(parent); j.Position.Center = c;
end

function dflt(S, j)
t = Stateflow.Transition(S); t.Destination = j; t.DestinationOClock = 0;
c = j.Position.Center; t.SourceEndpoint = c - [0 40]; t.Midpoint = c - [0 20];
end

function lbl(t, side)
% label centred on the transition midpoint, above (side < 0) or below (side > 0)
lp = t.LabelPosition; mp = t.Midpoint;
if side < 0, t.LabelPosition = [mp(1)-lp(3)/2 mp(2)-lp(4)-2 lp(3:4)];
else,        t.LabelPosition = [mp(1)-lp(3)/2 mp(2)+2 lp(3:4)]; end
end

function nl(b, src, dst, name)
% MAB na_0009/jc_0009: lines from an Inport or a subsystem/chart output show the propagated
% name; lines from basic blocks get their own label
h = add_line(b, src, dst, 'autorouting','on');
if isempty(name), return; end                   % branch of an already named line
if any(strcmp(get_param(get_param(h,'SrcBlockHandle'),'BlockType'), {'Inport','SubSystem'}))
    set_param(get_param(h,'SrcPortHandle'),'ShowPropagatedSignals','on');
else
    set_param(h,'Name',name);
end
end

function p = pp(blk, kind, k)
ph = get_param(blk,'PortHandles'); p = get_param(ph.(kind)(k),'Position');
end

% ====================================================================== tables
function M = timer_modes()
% name, superstate actions, substates {name, entry}, init, transitions {src dst label} by priority
std = sprintf('en: ET = 0;\ndu: ET = ET + min(inc, ETM - ET);');   % ETM = type max: ET saturates without an overflow
M = struct('name',{},'en',{},'states',{},'init',{},'tr',{});
M(end+1) = struct('name','TON','en',std, 'states',{{ ...
    'Idle','en: Q = false; ET = 0; inc = 0;'; 'Timing','en: Q = false; inc = DT;'; 'On','en: Q = true; inc = 0;'}}, ...
    'init','Idle', 'tr',{{ 'Idle','On','[IN && ET >= PT]'; 'Idle','Timing','[IN]'
    'Timing','Idle','[!IN]'; 'Timing','On','[ET >= PT]'; 'On','Idle','[!IN]'}});
M(end+1) = struct('name','TOF','en',std, 'states',{{ ...
    'Off','en: Q = false; inc = 0;'; 'On','en: Q = true; ET = 0; inc = 0;'; 'Delay','en: Q = true; inc = DT;'}}, ...
    'init','Off', 'tr',{{ 'Off','On','[IN]'; 'On','Off','[!IN && ET >= PT]'; 'On','Delay','[!IN]'
    'Delay','On','[IN]'; 'Delay','Off','[ET >= PT]'}});
M(end+1) = struct('name','TP','en',std, 'states',{{ ...
    'Ready','en: Q = false; ET = 0; inc = 0;'; 'Pulse','en: Q = true; inc = DT;'; 'Wait','en: Q = false; inc = 0;'}}, ...
    'init','Ready', 'tr',{{ 'Ready','Wait','[IN && ET >= PT]'; 'Ready','Pulse','[IN]'
    'Pulse','Wait','[ET >= PT && IN]'; 'Pulse','Ready','[ET >= PT]'; 'Wait','Ready','[!IN]'}});
M(end+1) = struct('name','TPR','en',std, 'states',{{ ...
    'Ready','en: Q = false; ET = 0; inc = 0;'; 'PulseH','en: Q = true; inc = DT;'
    'PulseL','en: Q = true; inc = DT;'; 'Wait','en: Q = false; inc = 0;'}}, ...
    'init','Ready', 'tr',{{ 'Ready','Wait','[IN && ET >= PT]'; 'Ready','PulseH','[IN]'
    'PulseH','Wait','[ET >= PT && IN]'; 'PulseH','Ready','[ET >= PT]'; 'PulseH','PulseL','[!IN]'
    'PulseL','Wait',sprintf('[IN && PT == 0]\n{ET = 0;}'); 'PulseL','PulseH',sprintf('[IN]\n{ET = 0;}'); 'PulseL','Ready','[ET >= PT]'
    'Wait','Ready','[!IN]'}});
M(end+1) = struct('name','TONR','en',std, 'states',{{ ...
    'Paused','en: Q = false; inc = 0;'; 'Accum','en: Q = false; inc = DT;'; 'Done','en: Q = true; inc = 0;'}}, ...
    'init','Paused', 'tr',{{ 'Paused','Done','[ET >= PT && (IN || ET > 0)]'; 'Paused','Accum','[IN]'
    'Accum','Done','[ET >= PT]'; 'Accum','Paused','[!IN]'}});
M(end+1) = struct('name','DEB','en',std, 'states',{{ ...
    'Low','en: Q = false; ET = 0; inc = 0;'; 'PendH','en: Q = false; inc = DT;'
    'High','en: Q = true; ET = 0; inc = 0;'; 'PendL','en: Q = true; inc = DT;'}}, ...
    'init',{{'IC0','High','Low'}}, 'tr',{{ 'Low','High','[IN && ET >= PT]'; 'Low','PendH','[IN]'
    'PendH','Low','[!IN]'; 'PendH','High','[ET >= PT]'
    'High','Low','[!IN && ET >= PT_off]'; 'High','PendL','[!IN]'
    'PendL','High','[IN]'; 'PendL','Low','[ET >= PT_off]'}});
M(end+1) = struct('name','BLINK','en',std, 'states',{{ ...
    'Idle','en: Q = false; ET = 0; inc = 0;'; 'On','en: Q = true; ET = 0; inc = DT;'; 'Off','en: Q = false; ET = 0; inc = DT;'}}, ...
    'init','Idle', 'tr',{{ 'Idle','On','[IN]'; 'On','Idle','[!IN]'; 'On','Off','[ET >= PT]'
    'Off','Idle','[!IN]'; 'Off','On','[ET >= PT_off]'}});
M(end+1) = struct('name','MINONOFF', ...      % ET = time since the last switch (or power-up)
    'en',sprintf('en: ET = 0; unlocked = !SL0;\ndu: ET = ET + min(DT, ETM - ET);'), 'states',{{ ...
    'Off','en: Q = false;'; 'On','en: Q = true;'}}, ...
    'init',{{'IC0','On','Off'}}, 'tr',{{ ...
    'Off','On',sprintf('[IN && (unlocked || ET >= PT_off)]\n{ET = 0; unlocked = false;}')
    'On','Off',sprintf('[!IN && (unlocked || ET >= PT)]\n{ET = 0; unlocked = false;}')}});
end

function B = timer_blocks()
c = {'PT','edit','Preset time PT [s] (value or Simulink.Parameter)','1'
     'TaskRate','edit','Task rate [s] (value or Simulink.Parameter)','0.01'
     'WordLength','popup','Time word length [bit]','32'
     'PTSource','popup','PT source','Parameter'};
o = {'ShowR','checkbox','Show reset input R','off'; 'ShowET','checkbox','Show elapsed time output ET','off'};
off = @(prompt) {'PT_off','edit',prompt,'1'};
ic  = {'IC','edit','Initial output IC (0/1)','0'};
opts = struct('WordLength',{{'32','16'}},'PTSource',{{'Parameter','Input port'}}, ...
    'Mode',{{'TON','TOF','TP','TPR','TONR','DEB','BLINK','MINONOFF'}});
ps = @(mode, extra) sprintf(['struct(''Mode'',%s,''TaskRate'',TaskRate,''WordLength'',WordLength,' ...
    '''PTSource'',PTSource,''PT'',PT,''ShowR'',%s,''ShowET'',ShowET%s)'], mode, extra{1}, extra{2});
wf = @(xi,yi,xo,yo) sprintf(['plot(%s,%s);\ncolor(''blue'');\nplot(%s,%s);'], ...
    mat2str(0.28+0.44*xi,3), mat2str(0.56+0.26*yi,3), mat2str(0.28+0.44*xo,3), mat2str(0.14+0.26*yo,3));
B = struct('name',{},'desc',{},'prm',{},'opts',{},'pstruct',{},'icon',{},'watchdog',{},'chart',{});
add = @(B,n,d,prm,pst,icon,wd) [B struct('name',n,'desc',d,'prm',{prm},'opts',opts,'pstruct',pst,'icon',icon,'watchdog',wd,'chart','')];
B = add(B,'TON', ['On-delay: Q = 1 once IN has been true for PT (Q rises N = PT/TaskRate steps ' ...
    'after IN). IN false: Q = 0, ET = 0. ET stops at expiry.'], [c; o], ps('''TON''',{'ShowR',''}), ...
    wf([0 .15 .15 .85 .85 1],[0 0 1 1 0 0],[0 .5 .5 .85 .85 1],[0 0 1 1 0 0]), false);
B = add(B,'TOF', ['Off-delay: Q = 1 while IN is true and for PT after IN falls. IN true again ' ...
    'during the delay: no drop-out.'], [c; o], ps('''TOF''',{'ShowR',''}), ...
    wf([0 .15 .15 .45 .45 1],[0 0 1 1 0 0],[0 .15 .15 .8 .8 1],[0 0 1 1 0 0]), false);
B = add(B,'TP', ['Pulse: a rising IN gives Q = 1 for exactly PT. Not retriggerable: the next ' ...
    'pulse needs IN false then true. Retriggerable: a rising IN during the pulse restarts it.'], ...
    [c; {'Retriggerable','checkbox','Retriggerable','off'}; o], ...
    ps('''TP''',{'ShowR',',''Retriggerable'',Retriggerable'}), ...
    wf([0 .15 .15 .3 .3 1],[0 0 1 1 0 0],[0 .15 .15 .65 .65 1],[0 0 1 1 0 0]), false);
B = add(B,'TONR', ['Retentive on-delay: ET counts while IN is true and is kept while IN is false. ' ...
    'Q = 1 once ET >= PT, until R.'], [c; o(2,:)], ps('''TONR''',{'''on''',''}), ...
    wf([0 .08 .08 .3 .3 .5 .5 .75 .75 1],[0 0 1 1 0 0 1 1 0 0],[0 .7 .7 1],[0 0 1 1]), false);
B = add(B,'Debounce', ['Debounce: Q takes the value of IN only after IN has kept it for PT ' ...
    '(false -> true) or PT_off (true -> false). Shorter glitches are ignored. Q starts at IC.'], ...
    [c(1:2,:); off('Debounce time true -> false PT_off [s]'); c(3:4,:); ic; o], ...
    ps('''DEB''',{'ShowR',',''PT_off'',PT_off,''IC'',IC'}), ...
    wf([0 .1 .1 .17 .17 .25 .25 .33 .33 .4 .4 1],[0 0 1 1 0 0 1 1 0 0 1 1],[0 .7 .7 1],[0 0 1 1]), false);
B(end).prm{1,3} = 'Debounce time false -> true PT [s] (value or Simulink.Parameter)';
B = add(B,'Blinker', 'Blinker: while IN is true, Q = 1 for PT then 0 for PT_off, repeated (on phase first). IN false: Q = 0.', ...
    [c(1:2,:); off('Off time PT_off [s]'); c(3:4,:); o], ps('''BLINK''',{'ShowR',',''PT_off'',PT_off'}), ...
    wf([0 .1 .1 1],[0 0 1 1],[0 .1 .1 .3 .3 .45 .45 .65 .65 .8 .8 1],[0 0 1 1 0 0 1 1 0 0 1 1]), false);
B(end).prm{1,3} = 'On time PT [s] (value or Simulink.Parameter)';
B = add(B,'MinOnOff', ['Minimum on/off time: Q follows IN, but stays true for at least PT and false ' ...
    'for at least PT_off. ET = time since the last switch. Q starts at IC; "Min off-time at start" ' ...
    'also applies the minimum times from power-up.'], ...
    [c(1:2,:); off('Minimum off-time PT_off [s]'); c(3:4,:); ic; {'StartLocked','checkbox','Min off-time at start','off'}; o], ...
    ps('''MINONOFF''',{'ShowR',',''PT_off'',PT_off,''IC'',IC,''StartLocked'',StartLocked'}), ...
    wf([0 .15 .15 .3 .3 1],[0 0 1 1 0 0],[0 .15 .15 .7 .7 1],[0 0 1 1 0 0]), false);
B(end).prm{1,3} = 'Minimum on-time PT [s] (value or Simulink.Parameter)';
B = add(B,'Watchdog', ['Watchdog: Q = 1 when IN (any data type) has not changed for PT, counted ' ...
    'from t = 0. ET = time since the last change.'], [c; o], ps('''TON''',{'ShowR',''}), ...
    wf([0 .1 .1 .2 .2 .3 .3 .4 .4 1],[0 0 1 1 0 0 1 1 0 0],[0 .75 .75 1],[0 0 1 1]), true);
B(end).prm{1,3} = 'Timeout PT [s] (value or Simulink.Parameter)';
B = add(B,'TimerCore', 'Generic timer: TimerChart with a selectable mode (TimerMode). PT_off, IC and Min off-time at start are used by DEB, BLINK and MINONOFF only.', ...
    [{'Mode','popup','Mode','TON'}; c(1:2,:); off('PT_off [s] (DEB, BLINK, MINONOFF)'); c(3:4,:); ic; ...
     {'StartLocked','checkbox','Min off-time at start (MINONOFF)','off'}; o], ...
    ps('Mode',{'ShowR',',''PT_off'',PT_off,''IC'',IC,''StartLocked'',StartLocked'}), ...
    'text(0.5,0.7,''Timer'',''horizontalAlignment'',''center'');\ntext(0.5,0.35,Mode,''horizontalAlignment'',''center'');', false);
B(end).icon = sprintf(B(end).icon);
end

function y = ifc(c, a, b)
if c, y = a; else, y = b; end
end

function note(b, desc, in, out)
% MAB jc_0603: layer description annotation, tags in the order Input:/Description:/Output:
old = find_system(b,'LookUnderMasks','all','SearchDepth',1,'FindAll','on','Type','annotation');
for k = 1:numel(old), delete(get_param(old(k),'Object')); end
w = @(tag, s) strjoin(textwrap({[tag ' ' s]}, 80), newline);
txt = strjoin({w('Input:',in), w('Description:',desc), w('Output:',out)}, newline);   % order of the check's tags
a = Simulink.Annotation([b '/description']); a.Text = txt; a.HorizontalAlignment = 'left';
n = numel(strsplit(txt, newline)); a.Position = [20 -20-14*n 520 -20];
end
