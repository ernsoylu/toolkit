function check_name(name, field, isNew)
%CHECK_NAME Rules for global names (project, tasks, modules, interfaces), docs/manager_design.md section 3
%   "Names": a valid MATLAB identifier (so no MATLAB keyword), no C keyword, no MAB-flagged name,
%   not the reserved endpoint prefix `io`; a new name must not exist on the MATLAB path.
if isstring(name) && isscalar(name), name = char(name); end
if ~ischar(name)
    error('toolkit:invalid', '%s: must be text.', field);
end
bad = @(why) error('toolkit:invalid', '%s: "%s" %s.', field, name, why);
if ~isvarname(name), bad('is not a valid MATLAB identifier (or is a keyword)'); end
ckw = {'auto', 'break', 'case', 'char', 'const', 'continue', 'default', 'do', 'double', 'else', ...
       'enum', 'extern', 'float', 'for', 'goto', 'if', 'inline', 'int', 'long', 'register', ...
       'restrict', 'return', 'short', 'signed', 'sizeof', 'static', 'struct', 'switch', 'typedef', ...
       'union', 'unsigned', 'void', 'volatile', 'while', 'bool', 'true', 'false'};
if any(strcmp(name, ckw)), bad('is a C keyword'); end
% CLAUDE.md "MAB naming": flagged by jc_0231 / jc_0222 / na_0019 in any case
mab = {'data', 'set', 'inv', 'assign', 'align', 'hold', 'sign', 'flip', 'reset', 'delta', 'mean', ...
       'max', 'min', 'init', 'initial'};
if any(strcmpi(name, mab)), bad('is flagged by the MAB naming checks'); end
if strcmp(name, 'io'), bad('is reserved (connection endpoints io.<interface>)'); end
if isNew && exist(name) ~= 0 %#ok<EXIST> any kind: variable, file, built-in, class
    bad(sprintf('already exists on the MATLAB path (%s)', which(name)));
end
end
