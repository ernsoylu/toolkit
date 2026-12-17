function register_boards()
%REGISTER_BOARDS Every toolkit board as a target.Board in this MATLAB session, so Model Settings >
%   Hardware Implementation > Hardware board lists it (by its title) and toolkit generate can
%   select it in ProjectERT. Session only (UserInstall false): nothing is written to the user's
%   MATLAB preferences. Run by the toolkit project startup and by generate.
% ponytail: a board already registered in this session is kept as it is; a toolkit update in the
% same session keeps the old processor until MATLAB restarts (update runs the new toolkit in a
% fresh process, so only an interactive session sees this).
have = target.get('Board');
have = string({have.Name});
for b = tk.boards()
    if any(have == b.title), continue; end
    x = target.create('Board', 'Name', b.title);
    x.Processors = target.get('Processor', b.processor);
    target.add(x, 'UserInstall', false, 'SuppressOutput', true);
end
end
