#!/usr/bin/env python3
"""Genera altstore-source.json (fuente para AltStore / SideStore).

Uso: make_source.py <owner/repo> <rama> <versión> <build> <ruta del ipa> <notas>
"""
import datetime
import json
import os
import sys

repo, branch, version, build, ipa, notes = sys.argv[1:7]
tag = f"build-{build}"
source = {
    "name": "Cuota",
    "identifier": f"io.github.{repo.replace('/', '.').lower()}.cuota",
    "subtitle": "Control de suscripciones",
    "website": f"https://github.com/{repo}",
    "apps": [{
        "name": "Cuota",
        "bundleIdentifier": "com.cuota.app",
        "developerName": repo.split("/")[0],
        "subtitle": "Suscripciones, recibos y recordatorios",
        "localizedDescription": "Controla tus suscripciones y recibos con avisos, calendario, widgets y gastos compartidos.",
        "iconURL": f"https://raw.githubusercontent.com/{repo}/{branch}/App/Resources/Assets.xcassets/AppIcon.appiconset/icon.png",
        "tintColor": "7C5CFF",
        "category": "utilities",
        "versions": [{
            "version": version,
            "buildVersion": build,
            "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "localizedDescription": notes or f"Compilación {build}",
            "downloadURL": f"https://github.com/{repo}/releases/download/{tag}/Cuota.ipa",
            "size": os.path.getsize(ipa),
            "minOSVersion": "17.0",
        }],
        "appPermissions": {
            "entitlements": ["com.apple.security.application-groups"],
            "privacy": {
                "NSCalendarsFullAccessUsageDescription": "Agrega tus cobros al Calendario.",
                "NSRemindersFullAccessUsageDescription": "Crea recordatorios de pago.",
                "NSFaceIDUsageDescription": "Protege tus datos con Face ID.",
                "NSPhotoLibraryUsageDescription": "Importa suscripciones desde capturas.",
            },
        },
    }],
    "news": [],
}
with open("altstore-source.json", "w") as f:
    json.dump(source, f, indent=2, ensure_ascii=False)
print(json.dumps(source, indent=2, ensure_ascii=False)[:600])
