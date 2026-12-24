#!/usr/bin/env python3
"""Structural checks only: this does not compile Swift or invoke Xcode.
"""
from pathlib import Path
import json
import re
import xml.etree.ElementTree as ET
# The checked-in project uses quoted OpenStep keys and scalar values.
# Parse that subset with the standard library, rejecting unrecognised tokens.
def parse_project(source):
    source = source.removeprefix('// !$*UTF8*$!')
    tokens = re.compile(r'\s*("(?:[^"\\]|\\.)*"|[{}()=;,])')
    pos = 0
    parts = []
    while source[pos:].strip():
        match = tokens.match(source, pos)
        assert match, f'Unexpected token at offset {pos}'
        parts.append(match[1])
        pos = match.end()
    i = 0
    def take(expected=None):
        nonlocal i
        assert i < len(parts), 'Unexpected end of project'
        item = parts[i]
        if expected is not None: assert item == expected, (expected, item)
        i += 1
        return item
    def value():
        item = take()
        if item == '{':
            result = {}
            while parts[i] != '}':
                key = json.loads(take())
                assert key not in result, f'Duplicate key: {key}'
                take('='); result[key] = value(); take(';')
            take('}')
            return result
        if item == '(':
            result = []
            while parts[i] != ')':
                result.append(value())
                if parts[i] != ')': take(',')
            take(')')
            return result
        return json.loads(item)
    result = value()
    assert i == len(parts)
    return result

root = Path(__file__).resolve().parents[1]
project_path = root / 'CoffeeToDesk.xcodeproj'
project = parse_project((project_path / 'project.pbxproj').read_text())
objects = project['objects']
assert project['rootObject'] in objects
assert objects[project['rootObject']]['isa'] == 'PBXProject'

def check_references(value):
    if isinstance(value, dict):
        for item in value.values(): check_references(item)
    elif isinstance(value, list):
        for item in value: check_references(item)
    elif isinstance(value, str) and re.fullmatch(r'[A-F0-9]{24}', value):
        assert value in objects, f'Dangling reference: {value}'
check_references(project)

resolved = {}
def visit(identifier, parent):
    item = objects[identifier]
    path = parent / item.get('path', '')
    if item['isa'] == 'PBXGroup':
        for child in item['children']: visit(child, path)
    elif item.get('sourceTree') == '<group>':
        assert path.exists(), f'Missing file: {path}'
        resolved[identifier] = path
visit(objects[project['rootObject']]['mainGroup'], root)

native = {item['name']: item for item in objects.values() if item['isa'] == 'PBXNativeTarget'}
assert set(native) == {'CoffeeToDesk', 'CoffeeToDeskTests'}

def phase_paths(target, phase_type):
    phases = [objects[key] for key in native[target]['buildPhases'] if objects[key]['isa'] == phase_type]
    assert len(phases) == 1
    return {resolved[objects[build]['fileRef']] for build in phases[0]['files']}
app_sources = phase_paths('CoffeeToDesk', 'PBXSourcesBuildPhase')
test_sources = phase_paths('CoffeeToDeskTests', 'PBXSourcesBuildPhase')
assert app_sources == set((root / 'CoffeeToDesk').glob('*.swift'))
assert test_sources == set((root / 'CoffeeToDeskTests').glob('*.swift'))
assert phase_paths('CoffeeToDesk', 'PBXResourcesBuildPhase') == {root / 'CoffeeToDesk/Assets.xcassets'}
app_id = next(key for key, value in objects.items() if value is native['CoffeeToDesk'])
dependency = objects[native['CoffeeToDeskTests']['dependencies'][0]]
assert dependency['target'] == app_id
assert objects[dependency['targetProxy']]['remoteGlobalIDString'] == app_id
for target in native.values():
    configurations = objects[target['buildConfigurationList']]['buildConfigurations']
    assert {objects[key]['name'] for key in configurations} == {'Debug', 'Release'}
    for key in configurations:
        settings = objects[key]['buildSettings']
        assert settings['PRODUCT_BUNDLE_IDENTIFIER'].startswith('com.example.coffeetodesk.demo')
        if target['name'] == 'CoffeeToDeskTests':
            assert settings['TEST_HOST'] == '$(BUILT_PRODUCTS_DIR)/CoffeeToDesk.app/CoffeeToDesk'
            assert settings['BUNDLE_LOADER'] == '$(TEST_HOST)'

scheme = ET.parse(project_path / 'xcshareddata/xcschemes/CoffeeToDesk.xcscheme').getroot()
for reference in scheme.iter('BuildableReference'):
    target = objects[reference.attrib['BlueprintIdentifier']]
    assert target['isa'] == 'PBXNativeTarget'
    assert reference.attrib['BlueprintName'] == target['name']
    assert reference.attrib['BuildableName'] == objects[target['productReference']]['path']
    assert reference.attrib['ReferencedContainer'] == 'container:CoffeeToDesk.xcodeproj'
assert scheme.find('TestAction/Testables/TestableReference/BuildableReference').attrib['BlueprintName'] == 'CoffeeToDeskTests'
assert scheme.find('LaunchAction/BuildableProductRunnable/BuildableReference').attrib['BlueprintName'] == 'CoffeeToDesk'
workspace = ET.parse(project_path / 'project.xcworkspace/contents.xcworkspacedata').getroot()
assert workspace.find('FileRef').attrib['location'] == 'self:'

images = 0
for contents in (root / 'CoffeeToDesk/Assets.xcassets').rglob('Contents.json'):
    for image in json.loads(contents.read_text()).get('images', []):
        assert (contents.parent / image['filename']).is_file()
        images += 1
print(f'PASS: Quoted OpenStep parsed, {len(objects)} objects, 2 targets, {len(app_sources)} app sources, {len(test_sources)} test source, {images} bundled images, shared Run/Test scheme and workspace.')
print('NOT RUN: Swift compile, asset compilation, simulator launch, XCTest, signing, archive.')
