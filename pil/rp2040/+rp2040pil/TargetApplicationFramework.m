classdef TargetApplicationFramework < rtw.pil.RtIOStreamApplicationFramework
%TARGETAPPLICATIONFRAMEWORK PIL main for the target; rtiostream comes from libpico_pil.a.
    methods
        function this = TargetApplicationFramework(componentArgs)
            this@rtw.pil.RtIOStreamApplicationFramework(componentArgs);
            this.addPILMain('target');
        end
    end
end
