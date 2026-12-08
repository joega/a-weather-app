package app

func alertSeverityRank(value any) int {
	severity, _ := value.(string)
	switch severity {
	case "Extreme":
		return 4
	case "Severe":
		return 3
	case "Moderate":
		return 2
	case "Minor":
		return 1
	default:
		return 0
	}
}

func alertSeverityName(rank int) string {
	return [...]string{"Unknown", "Minor", "Moderate", "Severe", "Extreme"}[rank]
}

// Callers supply already selected alerts; unknown provider values stay neutral.
func highestAlertSeverity(items []any) string {
	highest := 0
	for _, item := range items {
		if rank := alertSeverityRank(object(item)["severity"]); rank > highest {
			highest = rank
		}
	}
	return alertSeverityName(highest)
}
