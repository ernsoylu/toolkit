function toolkit(cmd, varargin)
%TOOLKIT Project manager: create and maintain projects that use the toolkit (next_steps.md).
%   toolkit new <folder> [Name n] [Board pico] [Tasks 'fast:0.01, slow:0.1'] [Ref v0.1.0]
%               [Source <local clone>] [Url <git url>] [Commit true]
%       New MATLAB project in an empty or missing folder: git repo, toolkit as a submodule
%       (pinned to Ref, default the newest release tag) and a referenced project, project.json,
%       sldd/<name>.sldd; then the pinned toolkit's `toolkit generate` in a fresh MATLAB.
%   toolkit generate
%       Rewrite the generated files of the open project from project.json.
%   toolkit module add <mod> Task <task> [In 'a:Type, b:Type[3]'] [Out 'c:Type']
%   toolkit module remove <mod> [Cascade true]
%   toolkit io add <name> <Kind> [Freq f] [Init v] [Safe v] [MaxFreq f] [Timeout s] [Edge e]
%   toolkit io remove <name> [Cascade true]  |  toolkit io list
%   toolkit connect <producer> <consumer>  |  toolkit disconnect <producer> <consumer>
%   toolkit connect auto [Yes true]
%       Endpoints are io.<interface> or <module>.<port>.
% Command and function syntax mean the same: toolkit new ~/work/heater Board pico
% == toolkit("new", "~/work/heater", "Board", "pico").
if nargin < 1, help toolkit; return; end
switch lower(char(cmd))
    case 'new',      tk.new(varargin{:});
    case 'generate', tk.args(varargin, struct(), 0); tk.generate();
    case 'module',   need(varargin); tk.module(varargin{:});
    case 'io',       need(varargin); tk.io(varargin{:});
    case 'connect'
        need(varargin);
        if strcmpi(varargin{1}, 'auto'), tk.connect('auto', varargin{2:end});
        else, tk.connect('connect', varargin{:}); end
    case 'disconnect', tk.connect('disconnect', varargin{:});
    otherwise
        error('toolkit:usage', 'Unknown command "%s" (known: new, generate, module, io, connect, disconnect).', char(cmd));
end
end

function need(a)
if isempty(a), error('toolkit:usage', 'Missing arguments: see help toolkit.'); end
end
