#pragma once

#include <QQuickItem>
#include <QQuickWindow>
#include <QTest>

inline QQuickItem* dashboardFixtureItem(QQuickItem* parent, const QString& name) {
    if (parent->objectName() == name)
        return parent;
    for (auto* child : parent->childItems())
        if (auto* found = dashboardFixtureItem(child, name))
            return found;
    return nullptr;
}

inline void scrollToForecastCard(QObject* root, const QString& id) {
    auto* window = qobject_cast<QQuickWindow*>(root->property("weatherWindow").value<QObject*>());
    QVERIFY(window);
    auto* view = root->findChild<QObject*>("forecastScroll");
    QVERIFY(view);
    auto* flick = qobject_cast<QQuickItem*>(view->property("contentItem").value<QObject*>());
    QVERIFY(flick);
    auto* content = flick->property("contentItem").value<QQuickItem*>();
    QVERIFY(content);
    const auto slotName = QStringLiteral("dashboardSlot_") + id;
    QTRY_VERIFY(dashboardFixtureItem(content, slotName));
    auto* slot = dashboardFixtureItem(content, slotName);
    auto* loader = dashboardFixtureItem(slot, QStringLiteral("dashboardSection_") + id);
    QVERIFY(loader);
    QTRY_VERIFY(slot->height() > 0 && flick->height() > 0);
    const auto scrollToSlot = [&] {
        const auto origin = flick->property("originY").toReal();
        const auto end =
            origin + qMax(0.0, flick->property("contentHeight").toReal() - flick->height());
        const auto scrollY = qBound(origin, slot->mapToItem(content, QPointF()).y() - 20, end);
        flick->setProperty("contentY", scrollY);
        return loader->property("item").value<QObject*>() != nullptr;
    };
    QTRY_VERIFY(scrollToSlot());
}
