import unittest
from xml.etree import ElementTree

from jms_android_plugin_registrant import defines_plugin_registrant


class PluginRegistrantTest(unittest.TestCase):
    def test_requires_a_callable_definition_in_the_exact_class(self):
        api = ElementTree.fromstring(
            '<api><package name="io.flutter.plugins"><class name="GeneratedPluginRegistrant" visibility="public">'
            '<method name="registerWith" visibility="public" static="true" return="void">'
            '<parameter name="arg0" type="io.flutter.embedding.engine.a"/></method></class></package></api>')
        self.assertTrue(defines_plugin_registrant(api))
        for node, field, wrong in [
                ("package", "name", "other"), (".//class", "name", "OtherRegistrant"),
                (".//method", "name", "renamed"), (".//method", "visibility", "private"),
                (".//method", "static", "false")]:
            with self.subTest(node=node, field=field):
                element = api.find(node)
                old = element.get(field)
                element.set(field, wrong)
                self.assertFalse(defines_plugin_registrant(api))
                element.set(field, old)
        method = api.find(".//method")
        method.remove(method.find("parameter"))
        self.assertFalse(defines_plugin_registrant(api))
