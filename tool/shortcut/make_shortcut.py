"""Builds the «دفتر الحسابات» shortcut: it takes {"m":[{"p": phone, "t": text}, ...]} from the app and
sends each text as a message to its phone, without showing anything."""
import plistlib, sys, uuid

NAME = 'دفتر الحسابات'
OBJ = '￼'


def u():
    return str(uuid.uuid4()).upper()


def out(uid, name):
    return {'Value': {'Type': 'ActionOutput', 'OutputUUID': uid, 'OutputName': name}, 'WFSerializationType': 'WFTextTokenAttachment'}


def tok(att):
    return {'Value': {'string': OBJ, 'attachmentsByRange': {'{0, 1}': att}}, 'WFSerializationType': 'WFTextTokenString'}


a1, a3, a4, grp = u(), u(), u(), u()
repeat_item = {'Type': 'Variable', 'VariableName': 'Repeat Item'}
actions = [
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.getvalueforkey',
     'WFWorkflowActionParameters': {'UUID': a1, 'WFDictionaryKey': 'm',
                                    'WFInput': {'Value': {'Type': 'ExtensionInput'}, 'WFSerializationType': 'WFTextTokenAttachment'}}},
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.repeat.each',
     'WFWorkflowActionParameters': {'GroupingIdentifier': grp, 'WFControlFlowMode': 0, 'WFInput': out(a1, 'Dictionary Value')}},
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.getvalueforkey',
     'WFWorkflowActionParameters': {'UUID': a3, 'WFDictionaryKey': 'p',
                                    'WFInput': {'Value': repeat_item, 'WFSerializationType': 'WFTextTokenAttachment'}}},
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.getvalueforkey',
     'WFWorkflowActionParameters': {'UUID': a4, 'WFDictionaryKey': 't',
                                    'WFInput': {'Value': repeat_item, 'WFSerializationType': 'WFTextTokenAttachment'}}},
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.sendmessage',
     'WFWorkflowActionParameters': {
         'ShowWhenRun': False,
         'IntentAppDefinition': {'BundleIdentifier': 'com.apple.MobileSMS', 'Name': 'Messages', 'TeamIdentifier': '0000000000'},
         'WFSendMessageContent': tok({'Type': 'ActionOutput', 'OutputUUID': a4, 'OutputName': 'Dictionary Value'}),
         'WFSendMessageActionRecipients': {
             'Value': {'WFContactFieldValues': [{'WFContactFieldValueType': 'TextToken',
                                                  'WFTextTokenValue': tok({'Type': 'ActionOutput', 'OutputUUID': a3, 'OutputName': 'Dictionary Value'})['Value']}]},
             'WFSerializationType': 'WFContactFieldValue'},
     }},
    {'WFWorkflowActionIdentifier': 'is.workflow.actions.repeat.each',
     'WFWorkflowActionParameters': {'GroupingIdentifier': grp, 'WFControlFlowMode': 2}},
]
wf = {
    'WFWorkflowActions': actions,
    'WFWorkflowClientVersion': '2607.0.2',
    'WFWorkflowMinimumClientVersion': 900,
    'WFWorkflowMinimumClientVersionString': '900',
    'WFWorkflowHasShortcutInputVariables': True,
    'WFWorkflowIcon': {'WFWorkflowIconStartColor': 4282601983, 'WFWorkflowIconGlyphNumber': 59511},
    'WFWorkflowImportQuestions': [],
    'WFWorkflowInputContentItemClasses': ['WFStringContentItem', 'WFDictionaryContentItem'],
    'WFWorkflowOutputContentItemClasses': [],
    'WFWorkflowTypes': [],
    'WFQuickActionSurfaces': [],
    'WFWorkflowHasOutputFallback': False,
    'WFWorkflowName': NAME,
}
with open(sys.argv[1] if len(sys.argv) > 1 else 'unsigned.shortcut', 'wb') as f:
    plistlib.dump(wf, f, fmt=plistlib.FMT_BINARY)
print('made', NAME)
