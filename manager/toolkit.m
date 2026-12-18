function toolkit(cmd, varargin)
%TOOLKIT Project manager: create and maintain projects that use the toolkit (docs/manager_design.md).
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
%   toolkit io remove <name> [Cascade true]  |  toolkit io list  |  toolkit io window
%   toolkit io assign <name> GP<n>|onboard:<resource> [Pull up|down|none] [Invert true] [Vref <mV>] [Board b]
%   toolkit io unassign <name> [Board b]
%   toolkit connect <producer> <consumer>  |  toolkit disconnect <producer> <consumer>
%   toolkit connect auto [Yes true]
%       Endpoints are io.<interface> or <module>.<port>.
%   toolkit board set <name>  |  toolkit board new <name> From <board>
%       Switch boards (pins that fit are carried over, the others reported) / make a project board
%       target/boards/<name>.json for a custom PCB.
%   toolkit set watchdog_ms <ms>
%       Hardware watchdog timeout of the firmware. Board and watchdog are also in Model Settings >
%       Code Generation > Toolkit (Apply runs these commands).
%   toolkit build [NoFirmware true] [AllowUnwired true]
%       generate, target code, firmware (Pico SDK + FreeRTOS) and its manifest in work/fw.
%   toolkit flash [Port /dev/ttyACM0] [Force true]
%       Flash the last build if it still matches the project; check the board runs it.
%   toolkit update [Ref v0.2.0] [Source <local clone>] [NoFirmware true]
%       Move the toolkit submodule (default: newest release tag) and build the project with it in
%       a fresh MATLAB; undone completely on failure. Needs a committed project.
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
    case 'board',    need(varargin); tk.board(varargin{:});
    case 'set',      tk.setting(varargin{:});
    case 'build',    tk.build(varargin{:});
    case 'flash',    tk.flash(varargin{:});
    case 'update',   tk.update(varargin{:});
    otherwise
        error('toolkit:usage', 'Unknown command "%s" (known: new, generate, module, io, connect, disconnect, board, set, build, flash, update).', char(cmd));
end
end

function need(a)
if isempty(a), error('toolkit:usage', 'Missing arguments: see help toolkit.'); end
end
