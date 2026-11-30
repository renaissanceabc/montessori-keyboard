import Testing

@testable import MontessoriCore

/// #26 ("follow the host's dark style so walnut meets the dark panel"): a field in a dark app can ask for a light
/// keyboard, which put maple on iOS's dark panel. Checked over every case there is.
struct AppearanceTests {
    @Test(arguments: TrayLook.FieldAsks.allCases)
    func `a dark host always gets walnut`(field: TrayLook.FieldAsks) {
        #expect(TrayLook.keyboard(field: field, hostIsDark: true) == .walnut)
    }

    @Test(arguments: [false, true])
    func `a field that asks for dark gets walnut`(hostIsDark: Bool) {
        #expect(TrayLook.keyboard(field: .dark, hostIsDark: hostIsDark) == .walnut)
    }

    @Test(arguments: [TrayLook.FieldAsks.standard, .light])
    func `a light host gets maple unless the field asks for dark`(field: TrayLook.FieldAsks) {
        #expect(TrayLook.keyboard(field: field, hostIsDark: false) == .maple)
    }
}
