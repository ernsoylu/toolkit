function plan = buildfile
%BUILDFILE buildtool check: run the tests in tests/ (written once by toolkit new; edit freely).
plan = buildplan(localfunctions);
plan.DefaultTasks = "check";
end

function checkTask(~)
% Tests in tests/ (subfolders included)
try
    currentProject;
catch
    openProject(fileparts(mfilename('fullpath')));
end
res = runtests(fullfile(fileparts(mfilename('fullpath')), 'tests'), 'IncludeSubfolders', true);
disp(table(res));
assertSuccess(res);
end
