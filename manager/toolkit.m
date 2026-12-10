function toolkit(cmd, varargin)
%TOOLKIT Project manager: create and maintain projects that use the toolkit (next_steps.md).
%   toolkit new <folder> [Name n] [Board pico] [Tasks 'fast:0.01, slow:0.1'] [Ref v0.1.0]
%               [Source <local clone>] [Url <git url>] [Commit true]
%       New MATLAB project in an empty or missing folder: git repo, toolkit as a submodule
%       (pinned to Ref, default the newest release tag) and a referenced project, project.json,
%       sldd/<name>.sldd; then the pinned toolkit's `toolkit generate` in a fresh MATLAB.
%   toolkit generate
%       Rewrite the generated files of the open project from project.json.
% Command and function syntax mean the same: toolkit new ~/work/heater Board pico
% == toolkit("new", "~/work/heater", "Board", "pico").
if nargin < 1, help toolkit; return; end
switch lower(char(cmd))
    case 'new',      tk.new(varargin{:});
    case 'generate', tk.args(varargin, struct(), 0); tk.generate();
    otherwise
        error('toolkit:usage', 'Unknown command "%s" (known: new, generate).', char(cmd));
end
end
