"""Generate the Xcode project with isolated Swift namespaces for the six embedded tools."""
from pathlib import Path
import json, plistlib

root = Path(__file__).resolve().parents[1]
proj = root / 'iFruit.xcodeproj'
schemes = proj / 'xcshareddata/xcschemes'
schemes.mkdir(exist_ok=True, parents=True)
obj = {}
def node(isa, **fields):
    key = 'F4' + ('%022X' % (len(obj) + 1))
    obj[key] = dict(isa=isa, **fields)
    return key

def configurations(base=None, **kwargs):
    rows=[]
    for name in ['Debug', 'Release']:
        args = dict(buildSettings=kwargs.copy(), name=name)
        if base: args['baseConfigurationReference'] = base
        if 'SDKROOT' in kwargs:
            args['buildSettings'].update(
                dict(SWIFT_OPTIMIZATION_LEVEL='-Onone', SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG',
                     ONLY_ACTIVE_ARCH='YES', ENABLE_TESTABILITY='YES') if name=='Debug'
                else dict(SWIFT_OPTIMIZATION_LEVEL='-O',SWIFT_COMPILATION_MODE='wholemodule',
                          DEBUG_INFORMATION_FORMAT='dwarf-with-dsym', VALIDATE_PRODUCT='YES'))
        rows.append(node('XCBuildConfiguration',**args))
    return node('XCConfigurationList', buildConfigurations=rows, defaultConfigurationIsVisible='0',
                defaultConfigurationName='Release')

def group(path):
    return node('PBXFileSystemSynchronizedRootGroup',path=path,sourceTree='<group>')

def reference(path, kind):
    return node('PBXFileReference', path=path, lastKnownFileType=kind, sourceTree='<group>')

def phase(kind, files=(), **options):
    return node('PBX'+kind+'BuildPhase', buildActionMask='2147483647', runOnlyForDeploymentPostprocessing='0',
                files=list(files), **options)

def link(key): return node('PBXBuildFile',fileRef=key)

products=[]
targets=[]
attrs={}
groups=[]
productGroup=node('PBXGroup',children=products,name='Products',sourceTree='<group>')
main=node('PBXGroup',children=groups,sourceTree='<group>')
project=node('PBXProject', attributes={'BuildIndependentTargetsInParallel':'1','LastUpgradeCheck':'1640',
    'TargetAttributes':attrs},buildConfigurationList=configurations(SDKROOT='iphoneos', SWIFT_VERSION='5.0',
    IPHONEOS_DEPLOYMENT_TARGET='16.0',CLANG_ENABLE_MODULES='YES',TARGETED_DEVICE_FAMILY='1'),
    developmentRegion='zh-Hans',knownRegions=['zh-Hans','en','Base'],mainGroup=main,
    preferredProjectObjectVersion='77',productRefGroup=productGroup,projectDirPath='',projectRoot='',targets=targets)

def dependency(target):
    proxy=node('PBXContainerItemProxy',containerPortal=project, proxyType='1',remoteGlobalIDString=target,
               remoteInfo=obj[target]['name'])
    return node('PBXTargetDependency',target=target,targetProxy=proxy)

def target(name, product, filetype, kind, cfg, sources, libs=(), extras=(), depends=()):
    ref=node('PBXFileReference',explicitFileType=filetype,includeInIndex='0',path=product,sourceTree='BUILT_PRODUCTS_DIR')
    products.append(ref)
    key=node('PBXNativeTarget',name=name, productName=name, buildConfigurationList=cfg,
            buildPhases=[phase('Sources'),phase('Frameworks',[link(r) for r in libs])]+list(extras),
            buildRules=[],dependencies=[dependency(t) for t in depends], fileSystemSynchronizedGroups=sources,
            productReference=ref,productType='com.apple.product-type.'+kind)
    targets.append(key)
    attrs[key]={'CreatedOnToolsVersion':'16.4'}
    return key,ref

cfg=reference('iFruit.xcconfig','text.xcconfig')
maplibre=reference('Vendor/MapLibre.xcframework','wrapper.xcframework')
sources=[group(d) for d in ['Phone','Media','Artwork']]
groups.extend(sources)
libs=[]
modules=[]
for short in ['WhatUp','Snapmatic','Pulse','YuanJiao','RydeMe','ScooterBros']:
    name='IF'+short
    mod=group('Modules/'+short)
    groups.append(mod)
    settings=configurations(SKIP_INSTALL='YES',PRODUCT_NAME=name,DEFINES_MODULE='YES',
                            SWIFT_INSTALL_OBJC_HEADER='NO',SWIFT_OBJC_INTERFACE_HEADER_NAME='')
    key,ref=target(name,'lib'+name+'.a','archive.ar','library.static',settings,[mod],
                   [maplibre] if short=='RydeMe' else [])
    modules.append(key)
    libs.append(ref)
embed=node('PBXBuildFile',fileRef=maplibre,settings={'ATTRIBUTES':['CodeSignOnCopy','RemoveHeadersOnCopy']})
app,_=target('iFruit','iFruit.app','wrapper.application','application',configurations(cfg),sources,
             libs+[maplibre],[phase('Resources'),phase('CopyFiles',[embed],dstPath='',dstSubfolderSpec='10',
                                                        name='Embed Frameworks')],modules)
tests=group('Tests')
test,_=target('iFruitUITests','iFruitUITests.xctest','wrapper.cfbundle','bundle.ui-testing',
              configurations(PRODUCT_NAME='iFruitUITests', PRODUCT_BUNDLE_IDENTIFIER='app.ifruit.handset.UITests',
                             GENERATE_INFOPLIST_FILE='YES', TEST_TARGET_NAME='iFruit'),[tests],[],[phase('Resources')],[app])
attrs[test]['TestTargetID']=app
groups.extend([tests,cfg,reference('Info.plist','text.plist.xml'),maplibre,productGroup])

def encode(value):
    if isinstance(value,list):return '('+''.join(encode(v)+',' for v in value)+')'
    if isinstance(value,dict):return '{ '+''.join(f'{k} = {encode(v)}; ' for k,v in value.items())+'}'
    return json.dumps(value)

objects='\n'.join(f'  {k} = {encode(v)};' for k,v in obj.items())
(proj/'project.pbxproj').write_text('// !$*UTF8*$!\n{\n archiveVersion = 1; classes = {}; objectVersion = 77;\n objects = {\n'
                                  +objects+'\n };\n rootObject = '+project+';\n}\n')

def buildref(key):
    t=obj[key]
    product=obj[t['productReference']]['path']
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{key}" BuildableName="{product}" BlueprintName="{t["name"]}" ReferencedContainer="container:iFruit.xcodeproj"/>'

(schemes/'iFruit.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1640" version="1.7">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
    {buildref(app)}
  </BuildActionEntry>
 </BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB">
   <Testables><TestableReference skipped="NO" parallelizable="NO">{buildref(test)}</TestableReference></Testables>
 </TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES">
   <BuildableProductRunnable runnableDebuggingMode="0">{buildref(app)}</BuildableProductRunnable>
 </LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES"/>
 <AnalyzeAction buildConfiguration="Debug"/>
 <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>\n''')
