#include <QtTest>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QQmlExpression>
#include <QQmlContext>
#include <QTextLayout>
#include <QGlyphRun>
#include <QSet>
#include "../i18n.h"
class I18nTest : public QObject {
    Q_OBJECT
  private slots:
    void matching() {
        const QList<QPair<QString, QString>> cases{{"hi-IN", "hi"},
                                                   {"en-IN", "en"},
                                                   {"zh-Hant", "zh-Hant"},
                                                   {"zh-TW", "zh-Hant"},
                                                   {"zh_HK.UTF-8", "zh-Hant"},
                                                   {"zh-Hans-TW", "zh-Hans"},
                                                   {"zh-Hant-CN", "zh-Hant"},
                                                   {"ru-RU", "uk"},
                                                   {"pl-PL", "pl"},
                                                   {"ar-SA", ""},
                                                   {"zh-Latn", ""},
                                                   {"zh-Latn-TW", ""},
                                                   {"zh-Hant-u-nu-latn", "zh-Hant"},
                                                   {"zh-TW-u-nu-latn", "zh-Hant"},
                                                   {"zh-u-nu-latn", "zh-Hans"},
                                                   {"zh_TW@stroke", "zh-Hant"}};
        for (const auto& row : cases)
            QCOMPARE(NativeI18n::match(row.first), row.second);
        QCOMPARE(NativeI18n::detect({"ar-SA", "hi-IN", "en-US"}), QString("hi"));
        QCOMPARE(NativeI18n::detect({"ar-SA"}), QString("en"));
    }
    void installedScriptFontsAndShaping() {
        const QStringList scripts{
            QString::fromUtf8("日本語の天気"), QString::fromUtf8("简体中文天气"),
            QString::fromUtf8("繁體中文天氣"), QString::fromUtf8("Українська погода"),
            QString::fromUtf8("क्षेत्रीय मौसम"),  QString::fromUtf8("한국어 날씨")};
        const QStringList codes{"ja", "zh-Hans", "zh-Hant", "uk", "hi", "ko"};
        QQmlEngine engine;
        NativeI18n controller(&engine);
        for (int i = 0; i < scripts.size(); ++i) {
            const auto text = scripts[i];
            controller.setPreference(codes[i]);
            QTextLayout layout(text, QFont(controller.fontFamily(), 16));
            layout.beginLayout();
            auto line = layout.createLine();
            line.setLineWidth(800);
            layout.endLayout();
            QVERIFY(line.isValid());
            const auto runs = layout.glyphRuns();
            QVERIFY(!runs.isEmpty());
            for (const auto& run : runs) {
                QVERIFY(run.rawFont().isValid());
                for (auto glyph : run.glyphIndexes())
                    QVERIFY2(glyph != 0, qPrintable(text));
                qInfo().noquote() << text << run.rawFont().familyName()
                                  << run.glyphIndexes().size();
            }
        }
    }
    void bundledCatalogsAndPluralCategories() {
        const QStringList languages{"en",      "es", "fr", "de", "pt", "ja", "zh-Hans",
                                    "zh-Hant", "uk", "hi", "it", "ko", "id", "pl"};
        for (const auto& code : languages) {
            CatalogTranslator catalog;
            QVERIFY2(catalog.read(code), qPrintable(code));
            QVERIFY2(!catalog.translate("App", "Weather forecast").isEmpty(), qPrintable(code));
            QVERIFY(catalog.translate("Provider", "Weather forecast").isEmpty());
        }
        for (const auto& code : {QString("uk"), QString("pl")}) {
            CatalogTranslator catalog;
            QVERIFY(catalog.read(code));
            const QStringList forms = code == "uk"
                                          ? QStringList{"%n година", "%n години", "%n годин"}
                                          : QStringList{"%n godzina", "%n godziny", "%n godzin"};
            for (const auto& row : QList<QPair<int, int>>{
                     {1, 0}, {2, 1}, {5, 2}, {11, 2}, {21, code == "uk" ? 0 : 2}, {22, 1}})
                QCOMPARE(catalog.translate("App", "%n hour(s)", nullptr, row.first),
                         forms[row.second]);
        }
        CatalogTranslator hindi;
        QVERIFY(hindi.read("hi"));
        QCOMPARE(hindi.translate("App", "%n hour(s)", nullptr, 0), QString::fromUtf8("%n घंटा"));
        QCOMPARE(hindi.translate("App", "%n hour(s)", nullptr, 2), QString::fromUtf8("%n घंटे"));
    }
    void sharedJavaScriptUsesNativeRegionalFormat() {
        QQmlEngine engine;
        NativeI18n controller(&engine, QLocale("en_IN"));
        QQmlComponent component(&engine);
        component.setData(
            "import QtQml\nimport \"qrc:/ui/qml/Forecast.js\" as Forecast\nQtObject {}", QUrl());
        QScopedPointer<QObject> scope(component.create());
        QVERIFY2(scope, qPrintable(component.errorString()));
        QQmlExpression number(qmlContext(scope.data()), scope.data(),
                              "Forecast.displayNumber(1234567, 0)");
        QCOMPARE(number.evaluate().toString(), QString("12,34,567"));
        QVERIFY(!number.hasError());
        QQmlExpression time(
            qmlContext(scope.data()), scope.data(),
            "Forecast.localTime('2026-11-01T05:30:00Z', 'America/New_York', 'long')");
        QCOMPARE(time.evaluate().toString(),
                 controller.date("2026-11-01T05:30:00Z", "America/New_York", "long"));
        QVERIFY(!time.hasError());
    }
    void indianRegionalFormat() {
        QQmlEngine engine;
        NativeI18n controller(&engine, QLocale("en_IN"));
        QCOMPARE(controller.number(1234567, 0), QString("12,34,567"));
        controller.setPreference("hi");
        QCOMPARE(controller.number(1234567, 0), QString("12,34,567"));
        QCOMPARE(controller.preference(), QString("hi"));
        controller.setPreference("auto");
        QCOMPARE(controller.preference(), QString("auto"));
    }
    void forecastDayOrdinals() {
        QQmlEngine engine;
        // Regional date order must not expand the forecast label again.
        NativeI18n controller(&engine, QLocale("en_DK"));
        controller.setPreference("en");
        const QStringList ordinals{"1st",  "2nd",  "3rd",  "4th",  "5th",  "6th",  "7th",  "8th",
                                   "9th",  "10th", "11th", "12th", "13th", "14th", "15th", "16th",
                                   "17th", "18th", "19th", "20th", "21st", "22nd", "23rd", "24th",
                                   "25th", "26th", "27th", "28th", "29th", "30th", "31st"};
        for (int day = 1; day <= 31; ++day) {
            const QDate date(2026, 12, day);
            const auto expected = QLocale("en").dayName(date.dayOfWeek(), QLocale::ShortFormat) +
                                  " " + ordinals[day - 1];
            QCOMPARE(
                controller.date(date.toString(Qt::ISODate), "Pacific/Auckland", "forecast_day"),
                expected);
        }
        QCOMPARE(controller.date("2026-12-07", "UTC", "forecast_day"), QString("Mon 7th"));
        QCOMPARE(controller.date("2026-12-16", "UTC", "forecast_day"), QString("Wed 16th"));
        QCOMPARE(controller.date("2027-01-01T00:30:00Z", "America/New_York", "forecast_day"),
                 QString("Thu 31st"));
        QCOMPARE(controller.date("2027-01-01T00:30:00Z", "UTC", "forecast_day"),
                 QString("Fri 1st"));
        const QLocale regional("en_DK");
        QCOMPARE(controller.date("2026-12-07", "UTC", "day"),
                 "Mon " + regional.toString(QDate(2026, 12, 7), QLocale::ShortFormat));
        QCOMPARE(controller.date("2026-12-07", "UTC", "date"),
                 regional.toString(QDate(2026, 12, 7), QLocale::ShortFormat));
    }
    void localizedForecastDays() {
        QQmlEngine engine;
        NativeI18n controller(&engine, QLocale("en_US"));
        const QList<QPair<QString, QString>> labels{
            {"es", "lun 7"}, {"fr", "lun. 7"},      {"de", "Mo. 7"},       {"pt", "seg. 7"},
            {"ja", "月 7"},  {"zh-Hans", "周一 7"}, {"zh-Hant", "週一 7"}, {"uk", "пн 7"},
            {"hi", "सोम 7"}, {"it", "lun 7"},       {"ko", "월 7"},        {"id", "Sen 7"},
            {"pl", "pon. 7"}};
        for (const auto& label : labels) {
            controller.setPreference(label.first);
            QCOMPARE(controller.date("2026-12-07", "UTC", "forecast_day"), label.second);
        }
    }
    void forecastDateRegionalFormats_data() {
        QTest::addColumn<QString>("locale");
        QTest::addColumn<QString>("expected");
        QTest::newRow("US") << QString("en_US") << QString("Mon, Dec 7, 2026");
        QTest::newRow("UK") << QString("en_GB") << QString("Mon, 7 Dec 2026");
        QTest::newRow("Germany") << QString("de_DE") << QString("Mo., 7. Dez. 2026");
        QTest::newRow("France") << QString("fr_FR") << QString("lun. 7 déc. 2026");
        QTest::newRow("Japan") << QString("ja_JP") << QString("2026年12月7日月");
    }
    void forecastDateRegionalFormats() {
        QFETCH(QString, locale);
        QFETCH(QString, expected);
        QQmlEngine engine;
        NativeI18n controller(&engine, QLocale(locale));
        controller.setPreference("en");
        QCOMPARE(controller.date("2026-12-07", "Pacific/Auckland", "forecast_date"), expected);
        QCOMPARE(controller.date("2026-12-08T00:30:00Z", "America/New_York", "forecast_date"),
                 expected);
        QCOMPARE(controller.date("2026-12-08T00:30:00Z", "America/New_York", "saved_weather_time"),
                 expected + " · " + QLocale(locale).toString(QTime(19, 30), QLocale::ShortFormat) +
                     " EST");
        // Changing the UI language preserves the user's regional date format.
        controller.setPreference("fr");
        QCOMPARE(controller.date("2026-12-07", "UTC", "forecast_date"), expected);
    }
    void regionalClocksAndAmbiguousHours_data() {
        QTest::addColumn<QString>("region");
        QTest::newRow("US") << QString("en_US");
        QTest::newRow("UK") << QString("en_GB");
        QTest::newRow("German") << QString("de_DE");
        QTest::newRow("Japanese") << QString("ja_JP");
        QTest::newRow("Hindi") << QString("hi_IN");
    }
    void regionalClocksAndAmbiguousHours() {
        QFETCH(QString, region);
        const QLocale locale(region);
        QQmlEngine engine;
        NativeI18n controller(&engine, locale);
        controller.setPreference("en");
        for (int hour = 0; hour < 24; ++hour)
            QCOMPARE(controller.clock(hour), locale.toString(QTime(hour, 0), QLocale::ShortFormat));
        QCOMPARE(controller.clock(13, 30), locale.toString(QTime(13, 30), QLocale::ShortFormat));
        QCOMPARE(controller.clock(24), QString("Time unavailable"));
        QCOMPARE(controller.clock(-1), QString("Time unavailable"));
        const auto first =
            controller.date("2026-11-01T05:30:00Z", "America/New_York", "zoned_time");
        const auto second =
            controller.date("2026-11-01T06:30:00Z", "America/New_York", "zoned_time");
        QVERIFY(first.endsWith("EDT (-04:00)"));
        QVERIFY(second.endsWith("EST (-05:00)"));
        QVERIFY(first != second);
        const auto radar =
            controller.date("2026-11-01T06:30:17Z", "America/New_York", "long_seconds");
        QVERIFY(radar.contains(locale.toString(QTime(1, 30, 17), QLocale::LongFormat)));
        QVERIFY(radar.endsWith("EST (-05:00)"));
        QCOMPARE(controller.date("2026-12-08T00:30:00Z", "America/New_York", "weekday"),
                 locale.dayName(1, QLocale::ShortFormat));
        const auto clockBefore = controller.clock(13);
        controller.setPreference("fr");
        QCOMPARE(controller.clock(13), clockBefore);
    }
    void localizedPresentationHelpers_data() {
        QTest::addColumn<QString>("region");
        for (const auto* region : {"en_US", "en_GB", "de_DE", "fr_FR", "ja_JP", "hi_IN"})
            QTest::newRow(region) << QString(region);
    }
    void localizedPresentationHelpers() {
        QFETCH(QString, region);
        QQmlEngine engine;
        NativeI18n controller(&engine, QLocale(region));
        controller.setPreference("en");
        QQmlComponent component(&engine);
        component.setData(R"QML(
            import QtQml
            import "qrc:/ui/qml/Forecast.js" as Forecast
            import "qrc:/ui/qml/Share.js" as Share
            import "qrc:/ui/qml/Astronomy.js" as Astronomy
            import "qrc:/ui/qml/Changes.js" as Changes
            QtObject {}
        )QML",
                          QUrl());
        QScopedPointer<QObject> scope(component.create());
        QVERIFY2(scope, qPrintable(component.errorString()));
        auto evaluate = [&](const QString& source) {
            QQmlExpression expression(qmlContext(scope.data()), scope.data(), source);
            const auto value = expression.evaluate();
            if (expression.hasError())
                QTest::qFail(qPrintable(expression.error().toString()), __FILE__, __LINE__);
            return value;
        };
        const QString zone = "America/New_York";
        QCOMPARE(evaluate("Share.dateLabel('2026-12-07')").toString(),
                 controller.date("2026-12-07", "UTC", "forecast_date"));
        const auto repeated =
            evaluate("Forecast.precedingHour('2026-11-01T06:00:00Z', 'America/New_York')")
                .toString();
        QVERIFY(repeated.contains("EDT (-04:00)"));
        QVERIFY(repeated.contains("EST (-05:00)"));
        const auto midnight =
            evaluate("Forecast.precedingHour('2027-01-01T05:00:00Z', 'America/New_York')")
                .toString();
        QVERIFY(midnight.contains(controller.date("2026-12-31", "UTC", "date")));
        QVERIFY(midnight.contains(controller.date("2027-01-01", "UTC", "date")));
        const auto eventTime = controller.date("2026-12-07T12:04:00Z", zone, "zoned_time");
        QCOMPARE(evaluate("Astronomy.events([{kind:'rise',time:'2026-12-07T12:04:00Z',label:'WRONG "
                          "CLOCK'}], 'Rise', 'Set', 'America/New_York')")
                     .toString(),
                 "Rise " + eventTime);
        const auto window =
            evaluate("Astronomy.lightWindow({start:'2026-11-01T05:00:00Z',end:'2026-11-01T06:00:"
                     "00Z',label:'WRONG CLOCK'}, 'America/New_York')")
                .toString();
        QCOMPARE(window, repeated);
        const auto briefing =
            evaluate("Forecast.briefingText({low_c:null,peak_probability:0.8,peak_time:'2026-11-"
                     "01T06:00:00Z',peak_label:'WRONG "
                     "CLOCK',gust_m_s:null,temperature_complete:true,precipitation_complete:true,"
                     "wind_complete:true},'C','auto','America/New_York')")
                .toString();
        QVERIFY(briefing.contains(repeated));
        QVERIFY(!briefing.contains("WRONG CLOCK"));
        const auto changes =
            evaluate("Changes.values({kind:'wet_hours',start:'2026-12-07T18:00:00Z',end:'2026-12-"
                     "07T19:00:00Z',previous_start:'2026-12-07T16:00:00Z',previous_end:'2026-12-"
                     "07T17:00:00Z',range_label:'WRONG CLOCK',previous_range_label:'WRONG "
                     "CLOCK'},'C','auto','America/New_York')")
                .toString();
        QVERIFY(changes.contains(controller.date("2026-12-07T18:00:00Z", zone, "long_offset")));
        QVERIFY(changes.contains(controller.date("2026-12-07T16:00:00Z", zone, "long_offset")));
        QVERIFY(!changes.contains("WRONG CLOCK"));
        const auto afternoon =
            evaluate("Share.periods([{time:'2026-12-07T18:00:00Z',local_date:'2026-12-07',local_"
                     "hour:'WRONG CLOCK',temperature_c:10,precipitation_probability:0.8}], "
                     "'2026-12-07', v=>String(v), 'America/New_York')[1].temperatures")
                .toString();
        QCOMPARE(afternoon, QString("10"));
        QCOMPARE(
            evaluate("Share.periods([], '2026-12-07', v=>String(v), 'America/New_York')[0].range")
                .toString(),
            controller.clock(6) + "–" + controller.clock(12));
        const auto midnightChance =
            evaluate("Share.periods([{time:'2026-12-08T05:00:00Z',local_date:'2026-12-08',local_"
                     "hour:'WRONG CLOCK',temperature_c:10,precipitation_probability:0.8}], "
                     "'2026-12-07', v=>String(v), 'America/New_York')[2].precipitation")
                .toString();
        QVERIFY(midnightChance.contains("80%"));
        QCOMPARE(controller.date("2026-12-07T18:00:00Z", zone, "hour_number"), QString("13"));
    }
    void regionalTimeAndDST() {
        QQmlEngine engine;
        NativeI18n controller(&engine);
        const QString before = controller.date("2026-11-01T05:30:00Z", "America/New_York", "time");
        const QString after = controller.date("2026-11-01T06:30:00Z", "America/New_York", "time");
        QCOMPARE(before, after);
        QVERIFY(!before.isEmpty());
        const auto locale = controller.formatLocale();
        const auto numeric = controller.number(1234567, 0);
        controller.setPreference("hi");
        QCOMPARE(controller.formatLocale(), locale);
        QCOMPARE(controller.number(1234567, 0), numeric);
        controller.setPreference("auto");
        QCOMPARE(controller.preference(), QString("auto"));
    }
};
QTEST_MAIN(I18nTest)
#include "i18n_test.moc"
