import pathlib,os,sys,subprocess
q=pathlib.Path(__file__).resolve().parent
mode=sys.argv[1]
engine=pathlib.Path(os.environ.get('SN2_ENGINE_DIR',q.parent/'UE57/Engine'))
pr=q/'Subnautica2.uproject'
args=[str(engine/'Binaries/Win64/UnrealEditor-Cmd.exe'),str(pr),'-unattended','-userdir='+str(q/'Saved/UEUser'),'-NoZenAutoLaunch','-NoSharedDC','-NoTrace','-NoSplash','-NoSound','-NoP4','-NoLiveCoding','-NoSourceControl','-NoCrashDialog','-stdout','-FullStdOutLogOutput','-NoAssetRegistryCache','-NoAnalytics','-DDC=InstalledNoZenLocalFallback','-noscriptcompile','-NoAutoReimport','-NoShaderCompile','-NullRHI','-nopause','-NoPythonPipInstall','-abslog='+str(q/(mode+'.log'))]
if mode=='cook':args.extend(sys.argv[2:])
else:args+=['-run=pythonscript','-script='+str(q/(mode+'.py'))]
env=os.environ.copy()
for k in ('PYTHONPATH','PYTHONHOME'):env.pop(k,None)
with open(q/(mode+'.stdout'),'w') as f:
 result=subprocess.run(args,cwd=q,stdout=f,stderr=subprocess.STDOUT,env=env,creationflags=subprocess.CREATE_NO_WINDOW)
print(mode,'EXIT',result.returncode)
