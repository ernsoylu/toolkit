function [TMode, DT, TaskTs, IC0, SL0, pl_in, pl_out, ETM] = timer_mask_init(blk, p)
%TIMER_MASK_INIT Shared mask initialization of the lib_timers blocks.
%   Checks the parameters, picks the time type from TaskRate, sets the PT/PT_off port
%   types and shows/hides the optional ports (R, PT, PT_off inputs; ET output).
%   p fields: Mode (TimerMode literal), TaskRate, WordLength ('16'|'32'), PTSource
%   ('Parameter'|'Input port'), PT, ShowR, ShowET and, where the block has them:
%   PT_off, IC, StartLocked, Retriggerable.
%   Returns the TimerChart parameters (TMode, DT, TaskTs, IC0, SL0, ETM = time type max) and
%   the port labels.
d = struct('PT_off',0,'IC',0,'StartLocked','off','Retriggerable','off');
for f = fieldnames(d)', if ~isfield(p,f{1}), p.(f{1}) = d.(f{1}); end, end
if strcmp(p.Mode,'TP') && strcmp(p.Retriggerable,'on'), p.Mode = 'TPR'; end

% ---- time type: coarsest TimeScal step that divides TaskRate; ET += TaskRate per step
TaskTs = val(p.TaskRate); ms = TaskTs*1000;
if ~(isscalar(TaskTs) && TaskTs > 0 && abs(ms - round(ms)) <= 1e-9*ms)
    error('lib_timers:TaskRate','%s: TaskRate must be a positive multiple of 1 ms (got %g s).', blk, TaskTs);
end
ms = round(ms);
if mod(ms,100) == 0, res = '0p1'; r = 0.1; elseif mod(ms,10) == 0, res = '0p01'; r = 0.01;
else, res = '0p001'; r = 0.001; end
tt   = sprintf('TimeScal%s_u%s', res, p.WordLength);
tmax = (2^str2double(p.WordLength) - 1)*r; ETM = tmax;
TMode = TimerMode.(p.Mode); DT = TaskTs;
IC0 = logical(val(p.IC)) && any(strcmp(p.Mode,{'DEB','MINONOFF'}));   % initial Q
SL0 = strcmp(p.StartLocked,'on');
usesOff = any(strcmp(p.Mode, {'DEB','BLINK','MINONOFF'}));
isPar   = strcmp(p.PTSource,'Parameter');
exPT = 'PT'; exOff = 'PT_off';
if isPar
    exPT = chk(blk,'PT',val(p.PT),TaskTs,r,tmax,tt);
    if usesOff, exOff = chk(blk,'PT_off',val(p.PT_off),TaskTs,r,tmax,tt); end
end

% ---- port labels
pl_in = {'IN'}; showR = strcmp(p.ShowR,'on'); showET = strcmp(p.ShowET,'on');
if showR, pl_in{end+1} = 'R'; end
if ~isPar, pl_in{end+1} = 'PT'; if usesOff, pl_in{end+1} = 'PT_off'; end, end
pl_out = {'Q'}; if showET, pl_out{end+1} = 'ET'; end

% ---- optional ports (not in a locked library: there the block is the master copy)
bd = bdroot(blk);
if strcmp(get_param(bd,'BlockDiagramType'),'library') && strcmp(get_param(bd,'Lock'),'on'), return; end
put(blk,'R',      ifc(showR,'Inport','Constant'), 'TimerChart/2', {'Value','false','OutDataTypeStr','boolean'});
put(blk,'PT',     ifc(isPar,'Constant','Inport'), 'TimerChart/3', {'Value',exPT,'OutDataTypeStr',tt});
if getSimulinkBlockHandle([blk '/PT_off']) > 0             % only blocks whose chart has PT_off
    put(blk,'PT_off', ifc(usesOff && ~isPar,'Inport','Constant'), 'TimerChart/4', ...
        {'Value',ifc(usesOff,exOff,'0'),'OutDataTypeStr',tt});
end
put(blk,'ET',     ifc(showET,'Outport','Terminator'), 'TimerChart/2', {});
n = 1;
for nm = {'R','PT','PT_off'}
    b = [blk '/' nm{1}];
    if getSimulinkBlockHandle(b) > 0 && strcmp(get_param(b,'BlockType'),'Inport'), n = n + 1; set_if(b,'Port',num2str(n)); end
end
end

function put(blk, nm, kind, chartPort, prm)
% make <blk>/<nm> a block of type kind, connected to chartPort; set the params it has
b = [blk '/' nm]; isSrc = any(strcmp(kind,{'Inport','Constant'}));
if ~strcmp(get_param(b,'BlockType'), kind)
    if isSrc, ends = {[nm '/1'], chartPort}; else, ends = {chartPort, [nm '/1']}; end
    delete_line(blk, ends{:}); delete_block(b);
    % same layout as build_lib_timers: centred on the chart port; inports at the left edge
    [c, k] = strtok(chartPort,'/'); ph = get_param([blk '/' c],'PortHandles');
    if isSrc, y = get_param(ph.Inport(str2double(k(2:end))),'Position'); else, y = get_param(ph.Outport(str2double(k(2:end))),'Position'); end
    y = y(2);
    src = struct('Inport',{{'simulink/Sources/In1',[20 y-7 50 y+7]}}, 'Constant',{{'simulink/Sources/Constant',[150 y-10 230 y+10]}}, ...
                 'Outport',{{'simulink/Sinks/Out1',[480 y-7 510 y+7]}}, 'Terminator',{{'simulink/Sinks/Terminator',[480 y-10 500 y+10]}});
    add_block(src.(kind){1}, b, 'Position', src.(kind){2});
    h = add_line(blk, ends{:}, 'autorouting','on');   % Constant: own label; port/chart: propagated
    if strcmp(kind,'Constant'), set_param(h,'Name',nm); else, set_param(get_param(h,'SrcPortHandle'),'ShowPropagatedSignals','on'); end
end
op = get_param(b,'ObjectParameters');
for k = 1:2:numel(prm)
    if isfield(op, prm{k}) && ~(strcmp(kind,'Inport') && strcmp(prm{k},'Value')), set_if(b, prm{k}, prm{k+1}); end
end
end

function ex = chk(blk, nm, v, TaskTs, r, tmax, tt)
% returns the Constant value: the parameter name if exact (stays tunable), else the preset
% rounded up to whole task steps from the physical value (rounding to the storage step
% first would round 0.004 s down to 0 at r = 0.01)
if ~(isscalar(v) && v >= 0 && v <= tmax)
    error('lib_timers:PTRange','%s: %s = %g s is outside 0..%g s (%s).', blk, nm, v, tmax, tt);
end
du = round(TaskTs/r); s = v/TaskTs; n = round(s);
if abs(s - n) <= 1e-9*max(1,n), ex = nm; return; end
n = ceil(s); eff = n*du*r;
if n*du > round(tmax/r)
    error('lib_timers:PTRange','%s: %s = %g s rounds up to %g s, outside 0..%g s (%s).', blk, nm, v, eff, tmax, tt);
end
ex = sprintf('%d*%s', n*du, num2str(r));
warning('lib_timers:PTRounded', ['%s: %s = %g s is not a multiple of TaskRate %g s; ' ...
    'the timer expires at the next task step, after %g s.'], blk, nm, v, TaskTs, eff);
end

function x = val(x)
if isa(x,'Simulink.Parameter'), x = x.Value; end
x = double(x);
end

function set_if(b, name, v)
if ~strcmp(get_param(b,name), v), set_param(b, name, v); end
end

function y = ifc(c, a, b)
if c, y = a; else, y = b; end
end
