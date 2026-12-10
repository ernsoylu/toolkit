function v = version()
%VERSION Version of the toolkit this manager file belongs to: `git describe` of its own clone
%   (tag, commits since, -dirty), so a generated file names the toolkit that actually ran.
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
[s, v] = tk.run({'git', '-C', root, 'describe', '--tags', '--always', '--dirty'});
if s, v = 'unknown'; else, v = strtrim(v); end
end
